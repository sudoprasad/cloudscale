cat > docs/experiments/11b-hpa-60vu.md <<'EOF'
# CloudScale — Horizontal Pod Autoscaling Experiment

## Objective

Evaluate the effectiveness of Kubernetes Horizontal Pod
Autoscaling under a workload of 60 concurrent virtual users.

## Experimental Configuration

| Parameter | Configuration |
|---|---|
| Environment | Minikube |
| Load generator | k6 |
| Peak virtual users | 60 |
| Test duration | 4 minutes |
| CPU request per API pod | 200m |
| HPA CPU target | 55% |
| Fixed replicas | 2 |
| HPA replica range | 2–5 |
| Scale-down stabilization | 90 seconds |
| Trials per configuration | 3 |
| Total experiments | 6 |

## Aggregated Results

| Metric | Fixed | HPA enabled |
|---|---:|---:|
| Throughput (req/s) | 404.35 | 399.23 |
| Average latency (ms) | 2.70 | 4.09 |
| Median latency (ms) | 1.91 | 1.75 |
| P95 latency (ms) | 6.66 | 6.74 |
| P99 latency (ms) | 11.28 | 57.44 |
| HTTP failure rate | 0% | 0% |

Performance values represent arithmetic means across trials.

## Autoscaling Behaviour

| Trial | Peak CPU | Replica transitions | Provisioning time |
|---|---:|---|---:|
| 1 | 61% | 2 → 3 → 2 | 21s |
| 2 | 62% | 2 → 3 → 2 | 10s |
| 3 | 59% | 2 → 2 | N/A |

Provisioning times are approximate due to periodic sampling.

## Key Findings

- Processed 578,701 HTTP requests without request failures.
- Demonstrated automatic horizontal scaling and scale-down.
- Observed an average provisioning time of 15.5 seconds
  across two scaling events.
- HPA reduced median latency by 8.22%.
- HPA throughput decreased by 1.27%.
- Average P99 latency increased by 409.40%.
- Trial 3 remained within the default HPA tolerance boundary.

## Interpretation

The application maintained availability throughout all six
experiments. Two fixed replicas were sufficient to handle
the tested workload with lower average and tail latency.

Elevated P99 latency coincided with replica creation.
Potential contributors include JVM warm-up, resource
contention and application initialization.

Further instrumentation is required to determine causation.

## Limitations

- Single-node local Kubernetes cluster.
- Three trials per configuration.
- Fixed experiments always preceded HPA experiments.
- Shared resources between application and load generator.
- CPU-based autoscaling only.
- Run-level latency percentiles were averaged across trials.
- Results may differ in a multi-node cloud environment.

## Reproduction

Run the following commands from the project root using
unused trial numbers.

```bash
python3 tests/cloudscale_bench_v2.py --vus 60 --trial 4
python3 tests/cloudscale_bench_v2.py --vus 60 --trial 5
python3 tests/cloudscale_bench_v2.py --vus 60 --trial 6