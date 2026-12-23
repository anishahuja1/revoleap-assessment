# Current and proposed flow

Dashed lines are assumptions or unverified.

## Current
```mermaid
flowchart LR
  P[Order system] --> Q[SQS queue] --> L[Lambda, concurrency 100] --> API[Partner API, 50 req/s]
  API -->|429| L
  L -->|"retry loop: send new copy immediately, return success"| Q
  Q -.->|"path into DLQ unverified"| D[DLQ, 61 messages]
```

## Proposed
```mermaid
flowchart LR
  Q[SQS queue] -->|max concurrency 40| L[Lambda]
  L <--> I[(DynamoDB idempotency store)]
  L -->|rate-limited call with idempotency key| API[Partner API]
  API -->|429 or 5xx| L
  L -->|"report failed item, delay with backoff and jitter"| Q
  Q -->|after maxReceiveCount| D[DLQ]
  D --> R{Inspect} -->|approved, small batches| Q
  Q -.-> CW[CloudWatch alarms]
  L -.-> CW
  D -.-> CW
  CW --> SNS[SNS / pager] --> O[On-call engineer]
```
