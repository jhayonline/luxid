use bytes::Bytes;
use http_body_util::{BodyExt, Full};
use hyper::{header, Method, Request, StatusCode, Uri};
use hyper_util::client::legacy::{connect::HttpConnector, Client};
use hyper_util::rt::TokioExecutor;
use serde_json::json;
use std::collections::BTreeMap;
use std::error::Error;
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::sync::{watch, Barrier};

type HttpClient = Client<HttpConnector, Full<Bytes>>;
type Result<T> = std::result::Result<T, Box<dyn Error + Send + Sync>>;

#[derive(Clone, Copy)]
enum Work {
    Duration(Duration),
    Requests(usize),
}

struct Settings {
    url: Uri,
    connections: usize,
    work: Work,
    token: Option<header::HeaderValue>,
}

impl Settings {
    fn parse() -> Result<Self> {
        let mut args = std::env::args().skip(1);
        let mut url = None;
        let mut connections = 1;
        let mut work = None;
        let mut token = None;
        while let Some(option) = args.next() {
            match option.as_str() {
                "--url" => url = Some(args.next().ok_or("missing URL")?.parse::<Uri>()?),
                "--connections" => {
                    connections = args.next().ok_or("missing connection count")?.parse()?
                }
                "--duration" | "--requests" => {
                    if work.is_some() {
                        return Err("choose either --duration or --requests once".into());
                    }
                    let count = args.next().ok_or("missing work limit")?.parse::<usize>()?;
                    if count == 0 {
                        return Err("work limit must be positive".into());
                    }
                    work = Some(if option == "--duration" {
                        Work::Duration(Duration::from_secs(count.try_into()?))
                    } else {
                        Work::Requests(count)
                    });
                }
                "--write" => {
                    let value = std::env::var("LUXID_WRITE_TOKEN")?;
                    token = Some(format!("Bearer {value}").parse()?);
                }
                _ => return Err(format!("unknown option {option}").into()),
            }
        }
        let url = url.ok_or("expected --url http://127.0.0.1:PORT/PATH")?;
        if url.scheme_str() != Some("http") || url.host() != Some("127.0.0.1") {
            return Err("the benchmark URL must use http://127.0.0.1".into());
        }
        if connections == 0 {
            return Err("connection count must be positive".into());
        }
        Ok(Self {
            url,
            connections,
            work: work.unwrap_or(Work::Duration(Duration::from_secs(10))),
            token,
        })
    }

    fn request(&self) -> Result<Request<Full<Bytes>>> {
        let request = Request::builder().uri(self.url.clone());
        if let Some(token) = &self.token {
            return Ok(request
                .method(Method::POST)
                .header(header::AUTHORIZATION, token.clone())
                .header(header::CONTENT_TYPE, "application/json")
                .body(Full::new(Bytes::from_static(
                    br#"{"title":"Benchmark issue"}"#,
                )))?);
        }
        Ok(request.body(Full::default())?)
    }
}

#[derive(Default)]
struct Sample {
    latencies: Vec<Duration>,
    statuses: BTreeMap<u16, usize>,
    transport_errors: usize,
    transport_samples: Vec<String>,
}

async fn send(client: &HttpClient, settings: &Settings) -> Result<StatusCode> {
    let response = client.request(settings.request()?).await?;
    let status = response.status();
    let mut body = response.into_body();
    while let Some(frame) = body.frame().await {
        frame?;
    }
    Ok(status)
}

async fn sample(
    client: HttpClient,
    settings: Arc<Settings>,
    start: Instant,
    index: usize,
) -> Sample {
    let mut sample = Sample::default();
    let expected = if settings.token.is_some() {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    let mut sent = 0;
    let within_limit = |sent| match settings.work {
        Work::Duration(duration) => start.elapsed() < duration,
        Work::Requests(total) => {
            sent < total / settings.connections + usize::from(index < total % settings.connections)
        }
    };
    while within_limit(sent) {
        let before = Instant::now();
        sent += 1;
        match tokio::time::timeout(Duration::from_secs(15), send(&client, &settings)).await {
            Ok(Ok(status)) => {
                *sample.statuses.entry(status.as_u16()).or_default() += 1;
                if status == expected {
                    sample.latencies.push(before.elapsed());
                }
            }
            result => {
                sample.transport_errors += 1;
                if sample.transport_samples.len() < 3 {
                    let message = match result {
                        Ok(Err(err)) => {
                            let mut message = err.to_string();
                            let mut cause = err.source();
                            while let Some(error) = cause {
                                message.push_str(&format!(": {error}"));
                                cause = error.source();
                            }
                            message
                        }
                        Err(_) => "request timed out".to_owned(),
                        Ok(Ok(_)) => unreachable!(),
                    };
                    sample.transport_samples.push(message);
                }
            }
        }
    }
    sample
}

fn cpu_seconds() -> Result<f64> {
    let mut usage = std::mem::MaybeUninit::<libc::rusage>::uninit();
    if unsafe { libc::getrusage(libc::RUSAGE_SELF, usage.as_mut_ptr()) } != 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let usage = unsafe { usage.assume_init() };
    Ok((usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) as f64
        + (usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) as f64 / 1e6)
}

#[tokio::main]
async fn main() -> Result<()> {
    let settings = Arc::new(Settings::parse()?);
    let mut connector = HttpConnector::new();
    connector.set_nodelay(true);
    let client = Client::builder(TokioExecutor::new())
        .pool_max_idle_per_host(settings.connections)
        .retry_canceled_requests(false)
        .build(connector);
    let (start, _) = watch::channel(None::<Instant>);
    let ready = Arc::new(Barrier::new(settings.connections + 1));
    let mut workers = Vec::with_capacity(settings.connections);
    for index in 0..settings.connections {
        let mut signal = start.subscribe();
        let settings = Arc::clone(&settings);
        let ready = Arc::clone(&ready);
        let client = client.clone();
        workers.push(tokio::spawn(async move {
            ready.wait().await;
            let begin = signal.wait_for(Option::is_some).await.unwrap().unwrap();
            sample(client, settings, begin, index).await
        }));
    }

    ready.wait().await;
    let cpu_start = cpu_seconds()?;
    let begin = Instant::now();
    start.send_replace(Some(begin));
    let mut samples = Vec::with_capacity(workers.len());
    for worker in workers {
        samples.push(worker.await?);
    }
    let elapsed = begin.elapsed().as_secs_f64();
    let client_cpu = (cpu_seconds()? - cpu_start) / elapsed;
    let mut combined = Sample::default();
    for sample in samples {
        combined.latencies.extend(sample.latencies);
        combined.transport_errors += sample.transport_errors;
        let available = 5 - combined.transport_samples.len();
        combined
            .transport_samples
            .extend(sample.transport_samples.into_iter().take(available));
        for (status, count) in sample.statuses {
            *combined.statuses.entry(status).or_default() += count;
        }
    }
    combined.latencies.sort_unstable();
    let successes = combined.latencies.len();
    let p99_ms = (successes > 0)
        .then(|| combined.latencies[(successes * 99).div_ceil(100) - 1].as_secs_f64() * 1000.0);
    println!(
        "{}",
        json!({
            "connections": settings.connections,
            "seconds": elapsed,
            "successes": successes,
            "requests_per_second": successes as f64 / elapsed,
            "p99_ms": p99_ms,
            "statuses": combined.statuses,
            "errors": combined.transport_errors + combined.statuses.values().sum::<usize>() - successes,
            "client_cpu_cores": client_cpu,
            "transport_error_samples": (!combined.transport_samples.is_empty()).then_some(combined.transport_samples),
        })
    );
    Ok(())
}
