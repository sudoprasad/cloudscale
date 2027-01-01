# CloudScale performance comparison

**Decision.** Use two fixed API replicas for the next local deployment exercise. Both configurations handled the 60-VU workload with zero failed HTTP requests. HPA demonstrated elasticity, but these runs show no consistent latency or throughput advantage.

## Method

The experiment ran on a single Minikube node with k6, a Spring Boot API, a database and Redis. Each four-minute workload ramped to 60 virtual users (VUs). All three pairs ran fixed first, then HPA. The fixed configuration capped the autoscaler at two replicas. The HPA configuration allowed two to five replicas with a 55% CPU target and a 90-second scale-down stabilization window. Each API pod requested 200m CPU.

The primary comparison uses the median of the three run-level measurements for each metric. Each run contributes equally. The earlier [mean and sample standard deviation report](../../evidence/task11b/statistical-analysis-60vu.md) describes variability across the same runs.

## Primary results at 60 peak VUs

| Configuration | P95 ms | P99 ms | Requests/s | HTTP failed | Peak ready pods | Time to third ready pod |
|---|---:|---:|---:|---:|---:|---|
| Fixed | 6.64 | 11.15 | 404.43 | 0% | 2 | N/A |
| HPA enabled | 6.42 | 71.33 | 400.11 | 0% | 3 | 163 s among the two runs that scaled |

The median P95 improvement was **3.31%**, calculated as 100 × (6.64 − 6.42) / 6.64. Median throughput fell **1.07%**. Across six runs, k6 reported **0 failed HTTP requests out of 578,701**. These virtual users generated a variable request rate, so both latency and throughput matter.

| Trial | P95 fixed / HPA (ms) | P99 fixed / HPA (ms) | HPA peak CPU | HPA ready pods | Requested third pod | Third ready | Back to two |
|---|---|---|---:|---|---:|---:|---:|
| 1 | 6.79 / 6.40 | 11.15 / 88.99 | 61% | 2 → 3 → 2 | 150 s | 171 s | 409 s |
| 2 | 6.55 / 6.42 | 11.76 / 71.33 | 62% | 2 → 3 → 2 | 145 s | 155 s | 399 s |
| 3 | 6.64 / 7.40 | 10.92 / 12.01 | 59% | 2 throughout | — | — | — |

Times are sampled relative to load Job creation. The observed gaps between requesting and seeing a third ready pod were 21 s and 10 s. Trial 3 remains in every performance comparison. It has no time-to-third-pod observation. Its 59% peak is consistent with a 60.5% upper boundary if the cluster used the default 10% HPA tolerance.

## Interpretation and limitations

- P95 improved in two pairs. Trial 3 raised the HPA mean P95 to 6.74 ms against 6.66 ms fixed. This explains why the mean and median comparisons point in opposite directions.
- The two runs that added a replica had higher P99 values. Aggregate k6 output cannot locate slow requests relative to startup. JVM warm-up, contention for laptop CPU and database contention remain hypotheses.
- Every fixed run came first. Identical cache warm-up was not established. Redis entries with a five-minute TTL could expire between runs, and cold starts could affect the comparison. No separate cache-off experiment was included.
- Three pairs on one machine support a local demonstration. They do not establish production capacity or a causal effect of scaling.

## Earlier 35-VU baseline

One pair at 35 peak VUs produced 238.94 versus 238.90 requests/s and P95 of 6.58 versus 6.28 ms (fixed versus HPA). Both stayed at two ready replicas with zero HTTP failures. This exploratory pair is excluded from the 60-VU statistics.

## Reproduction

From the repository root, with the original local evidence available, run `python3 tests/analyze_task11b.py --vus 60 --trials 3` for the mean and sample SD report. For the primary comparison, take the median of each metric across trials 1–3 separately for fixed and scaled runs. Source files are the k6 logs and samples CSVs under `evidence/task11b/pair-60-{1,2,3}/{fixed,scaled}/`. Trial 1 used the original runner and its raw files because its combined summary was empty. Trials 2 and 3 used the revised runner.
