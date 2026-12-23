# Platform Engineer Intern: Round 01

## Start here
| Task | Read | Key decision |
|---|---|---|
| [1: Placement portal](task-1/) | [Architecture](task-1/architecture.md) | Pre-scale so one AZ can fail; state plainly that database failover would break the 5xx target |
| [2: Delivery queue](task-2/) | [Runbook](task-2/runbook.md) | Lower concurrency and stop the retry loop; reverting to 20 workers would not drain the queue |

## AI use and verification
AI (Claude) drafted the designs, code, diagrams, written answers and mock dashboard.

Checks run during drafting (local PostgreSQL):
- 30 concurrent identical submissions produced one row.
- Two concurrent claims for one seat produced one winner and 0 seats left.
- The latest-20 query used its index on 100,000 rows.
- The pipeline YAML parses and the deploy script passes a Bash syntax check.

Not tested: AWS deployment, pipeline execution, Lambda/SQS changes, scaling figures and alert thresholds. Capacity and backlog numbers are estimates. The dashboard uses sample data.
