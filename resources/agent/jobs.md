# Jobs, workers, mail, and scheduling

Use `luxid gen job send_receipt` to create a handler under `src/jobs/`. The module returns a function that receives a payload. Apply the queue migration before enqueueing work.

```lua
local Jobs = require("engine.queue.jobs")
Jobs.push("send_receipt", { order_id = order.id })
```

Run `luxid jobs work` to process work, `luxid jobs failed` to review terminal failures, and `luxid jobs retry <id>` to requeue a failed job. Workers can deliver mail using `engine.mail.mail`. Use `luxid gen schedule` to add schedule declarations in `src/schedule.lua`. Run `luxid schedule run` to enqueue due jobs.
