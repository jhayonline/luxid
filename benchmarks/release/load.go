package main

import (
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"sort"
	"sync"
	"syscall"
	"time"
)

type sample struct {
	latencies        []time.Duration
	statuses         map[int]int
	transportErrors  int
	transportSamples []string
}

func cpuSeconds() float64 {
	var usage syscall.Rusage
	if err := syscall.Getrusage(syscall.RUSAGE_SELF, &usage); err != nil {
		panic(err)
	}
	return float64(usage.Utime.Nano()+usage.Stime.Nano()) / float64(time.Second)
}

func main() {
	url := flag.String("url", "", "local benchmark URL")
	concurrency := flag.Int("connections", 1, "concurrent HTTP/1.1 requests")
	duration := flag.Duration("duration", 10*time.Second, "time to start requests")
	write := flag.Bool("write", false, "send an authenticated issue creation")
	flag.Parse()
	if *concurrency < 1 || *duration <= 0 {
		panic("invalid sample settings")
	}
	expected := 200
	if *write {
		expected = 201
	}
	transport := &http.Transport{MaxIdleConns: *concurrency, MaxIdleConnsPerHost: *concurrency, MaxConnsPerHost: *concurrency}
	defer transport.CloseIdleConnections()
	client := &http.Client{Transport: transport, Timeout: 15 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	token := os.Getenv("LUXID_WRITE_TOKEN")
	body := []byte(`{"title":"Benchmark issue"}`)
	results := make([]sample, *concurrency)
	start := make(chan struct{})
	var ready, done sync.WaitGroup
	ready.Add(*concurrency)
	done.Add(*concurrency)
	var deadline time.Time
	for i := range results {
		go func(s *sample) {
			defer done.Done()
			s.statuses = make(map[int]int)
			s.transportSamples = make([]string, 0, 3)
			ready.Done()
			<-start
			for time.Now().Before(deadline) {
				var req *http.Request
				var err error
				if *write {
					req, err = http.NewRequest("POST", *url, bytes.NewReader(body))
					if err == nil {
						req.Header.Set("Content-Type", "application/json")
						req.Header.Set("Authorization", "Bearer "+token)
					}
				} else {
					req, err = http.NewRequest("GET", *url, nil)
				}
				if err != nil {
					panic(err)
				}
				before := time.Now()
				resp, err := client.Do(req)
				if err != nil {
					s.transportErrors++
					if len(s.transportSamples) < 3 {
						s.transportSamples = append(s.transportSamples, err.Error())
					}
					continue
				}
				_, err = io.Copy(io.Discard, resp.Body)
				resp.Body.Close()
				if err != nil {
					s.transportErrors++
					if len(s.transportSamples) < 3 {
						s.transportSamples = append(s.transportSamples, err.Error())
					}
					continue
				}
				s.statuses[resp.StatusCode]++
				if resp.StatusCode == expected {
					s.latencies = append(s.latencies, time.Since(before))
				}
			}
		}(&results[i])
	}
	ready.Wait()
	cpuStart := cpuSeconds()
	begin := time.Now()
	deadline = begin.Add(*duration)
	close(start)
	done.Wait()
	elapsed := time.Since(begin).Seconds()
	clientCPU := (cpuSeconds() - cpuStart) / elapsed
	var latencies []time.Duration
	statuses := make(map[int]int)
	errors := 0
	var transportSamples []string
	for _, s := range results {
		errors += s.transportErrors
		for _, message := range s.transportSamples {
			if len(transportSamples) < 5 {
				transportSamples = append(transportSamples, message)
			}
		}
		for code, n := range s.statuses {
			statuses[code] += n
			if code != expected {
				errors += n
			}
		}
		latencies = append(latencies, s.latencies...)
	}
	sort.Slice(latencies, func(i, j int) bool { return latencies[i] < latencies[j] })
	var p99 *float64
	if len(latencies) > 0 {
		ms := float64(latencies[int(math.Ceil(.99*float64(len(latencies))))-1]) / float64(time.Millisecond)
		p99 = &ms
	}
	record := map[string]interface{}{
		"connections": *concurrency, "seconds": elapsed, "successes": len(latencies),
		"requests_per_second": float64(len(latencies)) / elapsed, "p99_ms": p99,
		"statuses": statuses, "errors": errors, "client_cpu_cores": clientCPU,
		"transport_error_samples": transportSamples,
	}
	if err := json.NewEncoder(os.Stdout).Encode(record); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
