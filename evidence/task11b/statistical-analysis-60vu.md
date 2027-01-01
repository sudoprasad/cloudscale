# CloudScale | 60 peak VUs per run

| Trial | HPA peak CPU | Peak ready (fixed / HPA) | Final ready (fixed / HPA) | P99 ms (fixed / HPA) |
|---|---:|---:|---:|---:|
| 1 | 61% | 2 / 3 | 2 / 2 | 11.15 / 88.99 |
| 2 | 62% | 2 / 3 | 2 / 2 | 11.76 / 71.33 |
| 3 | 59% | 2 / 2 | 2 / 2 | 10.92 / 12.01 |

Each run has equal weight. Values are means ± sample SD. Change uses the fixed mean as baseline. Percentiles are averaged across runs, with no pooling of requests.

| Metric | Fixed | HPA enabled | Change |
|---|---:|---:|---:|
| Requests | 97069.67 ± 67.12 | 95830.67 ± 666.81 | -1.28% |
| Requests/s | 404.35 ± 0.27 | 399.23 ± 2.75 | -1.27% |
| Average ms | 2.70 ± 0.05 | 4.09 ± 1.05 | +51.48% |
| Median ms | 1.91 ± 0.09 | 1.75 ± 0.50 | -8.22% |
| P95 ms | 6.66 ± 0.12 | 6.74 ± 0.57 | +1.20% |
| P99 ms | 11.28 ± 0.43 | 57.44 ± 40.33 | +409.40% |
| Failed requests | 0.00 ± 0.00 | 0.00 ± 0.00 | — |
| Peak CPU (%) | 60.67 ± 1.15 | 60.67 ± 1.53 | +0.00% |

Across 3 pairs, 2 HPA runs exceeded two ready replicas during load. HTTP failures totaled 0 across 578,701 requests.

Each fixed run preceded its HPA run. Run order and changing cluster conditions could affect the comparison. Run-level summaries cannot establish when slow requests occurred or what caused them.
