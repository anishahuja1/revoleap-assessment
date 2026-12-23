# CI/CD flow

```mermaid
flowchart TD
  C[Commit to main] --> T[Unit and integration tests]
  T -->|fail| X[Stop release]
  T -->|pass| B[Build image once, push to ECR<br/>immutable tag = commit SHA]
  B --> D[Record image digest]
  D --> S[Deploy digest to staging]
  S --> SH{Staging health check}
  SH -->|fail| X
  SH -->|pass| A[Manual approval]
  A --> K[Save current production task definition]
  K --> P[Deploy same digest to production]
  P --> H{Service stable and /health OK?}
  H -->|yes: success path| OK[Release complete]
  H -->|no: rollback path| RB[Redeploy saved task definition<br/>known good digest]
  RB --> V[Verify health, fail the pipeline, alert]
```

Notes
- The ECS deployment circuit breaker (with rollback) is also enabled. [scripts/deploy.sh](scripts/deploy.sh) fails the release if it fires, so a rolled-back deployment is never reported as success.
- Database changes must be backward compatible (expand, then contract), because rollback restores the image, not the schema.
- No releases between 08:00 and 10:00 on application day (team rule, enforced by the approver).
- **Untested:** the whole pipeline. Account IDs, names, URLs and the test command are placeholders.
