# PayLedger Intelligence

SQL-first payment reconciliation, risk monitoring and financial analytics on a reproducible synthetic dataset. The system simulates a payment processor reconciling captured payments against merchant settlement events, including partial credits, reversals, delayed settlements, duplicate deliveries and invalid records.

**Stack:** SQLite 3.38+, SQL, Python 3 standard library. No API, account, dependency installation or external dataset required. SQL implements the data model, synthetic data generation, ETL, business logic and reports; Python only orchestrates and exports.

## Quick start

```bash
python3 run.py build
python3 run.py summary
python3 run.py export
python3 -m unittest discover -s tests -v
```

On Windows, use `python` in place of `python3` if needed. The build creates `payledger.db`; the export creates 12 CSVs in `output/`. You can open the database in any SQLite-compatible GUI or query it with Python's `sqlite3` module. The `examples/` folder already contains actual exports. The build refuses to overwrite an existing database; choose a different `--db` path or explicitly remove the generated database to rebuild.

## Business questions

- Are merchants receiving the correct net amounts after payment processing fees?
- Which settlements are missing, short, overpaid or reversed? Which are past the 72-hour service-level agreement (SLA)?
- How much outstanding merchant shortfall should the operations team prioritize?
- Which transactions merit a risk review due to unusual amounts, velocity or repeated failures?
- How do payment success rates, fee revenue, monthly captured value and customer activity vary?

## Architecture

```mermaid
flowchart TD
    C[Customers and merchants] --> P[Payment fact table]
    R[Raw settlement deliveries] --> V[SQL validation and deduplication]
    V -->|Accepted| L[Settlement event ledger]
    V -->|Rejected| Q[Rejection audit table]
    P --> A[Analytical SQL views]
    L --> A
    A --> B[Reconciliation and SLA]
    A --> D[Risk review queue]
    A --> E[Financial KPIs and cohorts]
```

## Entity relationship model

```mermaid
erDiagram
    CUSTOMER ||--o{ PAYMENT : makes
    MERCHANT ||--o{ PAYMENT : receives
    PAYMENT ||--o{ SETTLEMENT_EVENT : reconciles
    SETTLEMENT_STAGE ||--o| SETTLEMENT_EVENT : accepted_as
    SETTLEMENT_STAGE ||--o| SETTLEMENT_REJECT : rejected_as
    CUSTOMER {
        integer customer_id PK
        text city
        text joined_on
    }
    MERCHANT {
        integer merchant_id PK
        text category
        integer fee_bps
    }
    PAYMENT {
        integer payment_id PK
        integer customer_id FK
        integer merchant_id FK
        integer amount_paise
        integer fee_paise
        text paid_at
        text status
    }
    SETTLEMENT_STAGE {
        integer raw_id PK
        text event_id
        integer payment_id
        text event_at
        text event_type
        integer amount_paise
    }
    SETTLEMENT_EVENT {
        text event_id PK
        integer raw_id FK
        integer payment_id FK
        text event_at
        text event_type
        integer amount_paise
    }
    SETTLEMENT_REJECT {
        integer raw_id PK
        text reason
    }
```

`reporting_config` is a singleton containing the as-of timestamp and SLA hours. Raw staging intentionally does not have a payment foreign key because invalid source deliveries must be retained for inspection. The accepted ledger enforces foreign keys. A stage record is either accepted or rejected, not both, under the provided ETL.

## Data and business rules

- 5,000 synthetic customers, 250 merchants, 25,000 payment attempts over August–October 2026; four payment methods and six customer cities.
- All monetary values are stored as integer paise (INR minor units), avoiding floating-point currency arithmetic. Processing fees use integer rounding to nearest paise from merchant basis points. Display conversions only use decimal-style output.
- A captured payment has expected settlement = gross amount − fee. Failed attempts have no fee or settlement expectation.
- Net settlement = sum of credits − sum of reversals. Positive variance means money is still owed; negative variance means overpayment. Overdue shortfall sums positive overdue variances rather than offsetting them with overpayments.
- Event-time snapshot uses an exclusive cutoff (`2026-11-01 00:00:00` UTC). SLA is 72 elapsed hours after payment; an exception is overdue when the reporting time is strictly later than the deadline and net settlement differs from expected.
- First arrival wins by raw ID, even when the first delivery is invalid. Duplicate deliveries, invalid amounts/types/timestamps, unknown payments, non-captured payments, and events before payment are rejected and retained. Appending new raw rows and rerunning ETL is supported; editing old deliveries is outside the model.
- Risk score: high amount (at least ₹100,000) = 40; at least five payment attempts in a trailing 10-minute window = 40; at least three failed attempts in that window = 20. Score 80+ is HIGH; other nonzero scores are REVIEW. Equal timestamp peers are included in the same window. These are review signals, not confirmed fraud.

## SQL reports

| File | Business output | SQL concepts |
|---|---|---|
| 01 | Executive financial summary | Conditional aggregation, subquery |
| 02 | Reconciliation status breakdown | GROUP BY, signed variance |
| 03 | Top 20 merchant exposures | DENSE_RANK, joins |
| 04 | Transaction risk review | Window RANGE, CASE |
| 05 | Daily KPIs and rolling trend | Moving average |
| 06 | Monthly gross growth | CTE, LAG, NULLIF |
| 07 | Payment method failure rate | Conditional aggregation |
| 08 | Top five spending ranks per city | Partitioned DENSE_RANK |
| 09 | Rejected record breakdown | Data-quality aggregation |
| 10 | Settlement exception work queue | Prioritization, ABS |
| 11 | Monthly SLA exception monitor | Date grouping, conditional metrics |
| 12 | Observed customer cohorts | Multi-stage CTEs, retention calculation |

## Reproduced results

These are actual query outputs from the supplied synthetic seed, not estimates or real business metrics.

| Metric | Result |
|---|---:|
| Payment attempts | 25,000 |
| Captured payments | 23,077 |
| Captured gross amount | ₹143,563,757.53 |
| Processing fees | ₹1,790,612.94 |
| Exact reconciliation rate | 83.94% |
| Overdue reconciliation exceptions | 3,657 |
| Overdue merchant shortfall | ₹12,456,339.41 |
| High-risk payment attempts | 26 |
| Raw settlement deliveries | 23,312 |
| Accepted settlement events | 23,077 |
| Rejected deliveries | 235 (229 duplicates + 6 invalid) |

## Explore the database

```sql
-- Prioritize open merchant exposure.
SELECT merchant_name, overdue_count,
       overdue_shortfall_paise / 100.0 AS shortfall_inr
FROM v_merchant_exposure
ORDER BY overdue_shortfall_paise DESC
LIMIT 10;

-- Check why individual payments require review.
SELECT payment_id, risk_score, attempts_10m, failures_10m
FROM v_payment_risk
WHERE risk_band = 'HIGH'
ORDER BY risk_score DESC;

-- Inspect a query plan and index selection.
EXPLAIN QUERY PLAN
SELECT payment_id, amount_paise
FROM payment
WHERE customer_id = 1
  AND paid_at >= '2026-10-01 00:00:00'
  AND paid_at < '2026-11-01 00:00:00';
```

Indexing targets customer/merchant time queries, event deduplication and payment-to-settlement lookups. No performance improvement percentage is claimed without a benchmark.

To append new raw events, insert into `settlement_stage`, commit, and run `python3 run.py etl`. A second run must not duplicate accepted events or rejections. To simulate a later report, update `reporting_config.as_of` and rerun the exports. The test suite verifies seed counts, foreign keys, raw classification, duplicate precedence, known business cases, cutoff logic, accounting identity, risk flags, idempotence, append processing, constraints and all reports.

## Repository layout

```text
payledger-intelligence/
  README.md
  run.py
  sql/            schema, seed, ETL, analytical views
  reports/        12 standalone business SQL queries
  examples/       actual CSV report outputs
  tests/          automated pipeline tests
  .gitignore
```

## Limitations and extensions

This is a portfolio simulation, not a production payment processor or fraud prevention system. The dataset is deterministic and artificial, not representative of real fraud prevalence. It uses one currency, a fixed fee model, full-batch classification of an append-only staging table, and an event-time rather than ingestion-time snapshot. The data does not capture chargebacks, real-time detection, processor batch balances or full accounting entries. Cohorts start at first observed captured payment, not necessarily first lifetime purchase; the newest cohort/month may be incomplete. Rolling averages operate on observed days. The late-event metric does not establish the exact first time a payment became fully reconciled. Risk thresholds are illustrative and not calibrated. SQLite was chosen for portable reproducibility; PostgreSQL migration, incremental watermarks, role-based access, and a BI dashboard are potential next steps, not implemented features.

## Interview preparation

Be able to explain why currency uses integer minor units; how one-to-many settlement events are aggregated before joins; how duplicate prevention differs from data validation; why overdue shortfall must not net against overpayments; how RANGE differs from ROWS; and how to verify an index with EXPLAIN QUERY PLAN. Run the project, inspect the source, modify a report and understand the results before presenting it as your own work. Disclose AI assistance if required by the employer.
