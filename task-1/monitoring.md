# Monitoring plan

| Target | Metric (CloudWatch) | Alert threshold and window | First action |
|---|---|---|---|
| p95 < 800 ms | ALB `TargetResponseTime` p95 | > 0.6 s warn, > 0.8 s page; 3 of 5 one-minute points | Check task CPU, DB connections, slow queries; add tasks only if the DB has headroom |
| 5xx < 1% | (`HTTPCode_ELB_5XX_Count` + `HTTPCode_Target_5XX_Count`) / `RequestCount` | > 0.5% warn, > 1% page; 3 of 5 one-minute points | Split ELB from target errors; check healthy hosts; roll back if it began with a release |

Supporting: `HealthyHostCount` per AZ, ECS CPU and memory, RDS `CPUUtilization` and `DatabaseConnections`.

`RequestCount` can omit requests rejected by the ALB itself, so the ratio is a close approximation.

## Following one request

```mermaid
flowchart LR
  C[Client] --> ALB[ALB adds X-Amzn-Trace-Id] --> API[API logs request_id and trace_id] --> DB[(DB call timed as a span)]
  API --> L[CloudWatch Logs]
  API --> X[X-Ray traces]
  L --> O[On-call]
  X --> O
```

Log: time, request_id, trace_id, route template, status, duration_ms, db_ms, AZ, image digest.
Never log: names, emails, phone numbers, student IDs, tokens, request bodies or SQL parameter values.

```
fields @timestamp, status, duration_ms, db_ms
| filter trace_id = "<id from the response header or ALB log>"
| sort @timestamp asc
```
