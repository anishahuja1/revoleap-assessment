# Runbook: delivery notifications delayed

## Impact (14:20 UTC)
- **Observed:** oldest message 530 s (limit 120 s), 21 sent/s against 35 in/s, 68 partner 429/s, 61 in DLQ.
- **Estimated backlog:** about 27,000 messages, interpolating `In - Sent` from 14:00 and assuming `In` excludes re-queued copies. Verify with `ApproximateNumberOfMessagesVisible`.
- **Trend:** still growing at about 14/s. Oldest age rose 410 to 530 s. Age likely **understates** delay, since each copy is a new message with a new timestamp.

## Hypothesis (not proven)
Concurrency 100 exceeds the 50 req/s limit; immediate re-queueing on 429 then creates a retry storm. Near-zero Lambda errors fit, because 429 is returned as success. How messages reach the DLQ is unexplained.

## Checks that could disprove it
1. Partner side: are we under 50 req/s, including rejected calls, while still getting 429? Is their quota reduced or the service degraded? Then our load is not the main cause.
2. Logs: if 429s are not dominated by repeats of the same delivery, the retry loop is not the main amplifier (assumes `delivery_id` and `status` are logged):
```
filter status = 429
| stats count(*) as attempts by delivery_id
| stats count(*) as deliveries, avg(attempts), max(attempts)
```

## First 15 minutes
| Minute | Action | Approval |
|---|---|---|
| 0-2 | Page primary on-call and service owner; open incident channel | none |
| 2-4 | Set event source **maximum concurrency to 40** (record old value). No purge, no replay | incident lead |
| 4-8 | Roll out hotfix: stop sending copies; report the item as failed with delayed visibility. Check DLQ retention so nothing expires | service owner |
| 8-12 | Check partner status and quota (partner contact) | none |
| 12-15 | Compare 429/s, sent/s, backlog; send stakeholder update | incident lead |

Reversible: restore the old setting. If 429s stay high, disable the event source mapping (messages wait in SQS) and escalate. If the hotfix is not ready, keep the lower limit; fast 429s can still loop.

**Reverting to 20 workers would not drain the queue:** at about 1 s each, capacity is 20/s against 35/s arrivals, so it grows by about 15/s. At 40 it drains about 5/s (about 90 minutes for 27,000); 45 drains about 10/s (about 45 minutes) but leaves less headroom. Raise only if 429s stay near zero.

## Safe retries and duplicates
- Rate limit calls to at most 45/s; concurrency alone is not a rate limit.
- Enable `ReportBatchItemFailures`; exponential backoff with jitter via `ChangeMessageVisibility`.
- Idempotency key = stable delivery ID plus notification type; conditional write in DynamoDB; pass the key to the partner if supported (**unverified**). Without that, a timeout after sending can still duplicate.
- Redrive policy: start `maxReceiveCount` at 8.

## DLQ, before any replay
Sample without deleting; group by error, age and delivery ID; confirm with the partner or sent records what was already delivered; drop stale notifications only with business approval. Replay 10 first, then at most 2-5/s, only while the main queue is healthy.

## Dashboard and alerts
Dashboard: in/s, sent/s, visible and in-flight messages, oldest age, partner 429/s, Lambda concurrency and throttles, DLQ depth.
- **Page:** oldest age > 120 s for 3 of 3 minutes. Action: check 429s and capacity.
- **Page:** 429 ratio > 5% of attempts for 5 minutes. Action: lower concurrency, check partner.

## Recovered when (all, for 15 minutes)
Oldest age < 120 s; backlog near baseline; 429 < 1% of attempts; sent/s at least in/s while draining; no new DLQ messages; every existing DLQ message has a recorded decision.
