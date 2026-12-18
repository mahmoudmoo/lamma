# Lamma — Test results

## Match load test (LAM-59, LAM-67)

`pnpm --filter @lamma/api test:load` plays 20 bot-only matches of 3 rounds at once against a real
Postgres with no bot delay, so the time between two saved versions of a match is the server's time
for one move (the bot's choice, the engine, the save and the broadcast).

| Run        | Where                                          | Matches | Moves | Throughput  | p50     | p95     | p99     | Max     |
| ---------- | ---------------------------------------------- | ------- | ----- | ----------- | ------- | ------- | ------- | ------- |
| 2026-12-18 | Local: 4 vCPU, Postgres 16 on the same machine | 20      | 3,621 | 548 moves/s | 34.0 ms | 46.9 ms | 57.8 ms | 70.1 ms |

Still to run: the same test against the staging Render instance with 10 simulated human sockets
chatting, recording memory as well. It waits on the deploy (LAM-46).
