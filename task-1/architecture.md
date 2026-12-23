# Deployment architecture

```mermaid
flowchart TB
  S[Students] -->|DNS lookup| R53[Route 53 alias]
  S -->|HTTPS 443| IGW[Internet gateway]
  subgraph VPC["VPC 10.0.0.0/16"]
    IGW --> ALB[Application Load Balancer<br/>ACM certificate, spans both public subnets]
    subgraph AZA[Availability Zone A]
      subgraph PubA["Public 10.0.0.0/24"]
        NATA[NAT gateway A]
      end
      subgraph AppA["Private app 10.0.10.0/24"]
        TA[ECS Fargate tasks :8080]
      end
      subgraph DbA["Private DB 10.0.20.0/24"]
        DB[(RDS PostgreSQL primary)]
      end
    end
    subgraph AZB[Availability Zone B]
      subgraph PubB["Public 10.0.1.0/24"]
        NATB[NAT gateway B]
      end
      subgraph AppB["Private app 10.0.11.0/24"]
        TB[ECS Fargate tasks :8080]
      end
      subgraph DbB["Private DB 10.0.21.0/24"]
        SB[(RDS standby)]
      end
    end
    ALB -->|HTTP 8080| TA
    ALB -->|HTTP 8080| TB
    TA -->|TLS 5432| DB
    TB -->|TLS 5432| DB
    DB -.synchronous replication.-> SB
    TA -->|443 outbound| NATA
    TB -->|443 outbound| NATB
  end
```

## Routes
| Subnet | Routes |
|---|---|
| Public (ALB, NAT) | local; 0.0.0.0/0 to internet gateway |
| App A / App B | local; 0.0.0.0/0 to NAT gateway in the same AZ |
| DB A / DB B | local only |

## Allowed ports and sources
| Security group | Inbound | Outbound |
|---|---|---|
| alb-sg | 443 from 0.0.0.0/0 | 8080 to app-sg |
| app-sg | 8080 from alb-sg | 5432 to db-sg; 443 to AWS APIs |
| db-sg | 5432 from app-sg | none required |

TLS ends at the ALB. ALB to task traffic is plain HTTP inside the VPC (assumption: acceptable to the college; otherwise use HTTPS targets).

## Scaling
Load test first. **Assumption:** one task (1 vCPU, 2 GB) sustains 25 req/s within the latency target.

- 200 req/s needs 8 tasks. To still have 8 after losing an AZ, run **16 (8 per AZ)**.
- Scheduled scaling: minimum 16 at 08:30, back to minimum 2 at 09:45 (IST).
- Target tracking on ALB `RequestCountPerTarget` covers surprises (maximum 24). The target is per minute: start at 900 (15 req/s).
- Normal load: 2 tasks, one per AZ.
- Database: size by load test. Connection pool of 10 per task, at most 240 connections; keep this below `max_connections`.

## IAM
- ECS execution role: pull from ECR, write logs, read only this app's secret.
- ECS task role: only the AWS calls the app makes (for example X-Ray writes).
- CI role: assumed through GitHub OIDC (no stored access keys), limited to this ECR repository, ECS service and `iam:PassRole` for the two roles above.
- Database password in Secrets Manager.

## Cost trade-off
Two NAT gateways cost more than one, but one would make the other AZ depend on it for outbound traffic. I keep two. The saving comes from running 16 tasks for only about 75 minutes on application day.

## Weakest point
There is a single database writer. A Multi-AZ instance failover typically takes 60 to 120 seconds. At 200 req/s for 30 minutes there are 360,000 requests, so the 1% error budget is 3,600, or **18 seconds** of total failure. A failover during the peak would miss the 5xx target. The API stays recoverable, and retries are safe, but I would not claim the target holds through a database failover. A Multi-AZ DB cluster fails over faster (typically under 35 seconds) at higher cost, and RDS Proxy can shorten disruption; both need testing.
