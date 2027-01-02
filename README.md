# CloudScale

![Java 21](https://img.shields.io/badge/Java-21-18466A)
![Spring Boot](https://img.shields.io/badge/Spring_Boot-417E29)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5)
![Prometheus](https://img.shields.io/badge/Prometheus-C54229)
![Grafana](https://img.shields.io/badge/Grafana-BA5518)
![k6](https://img.shields.io/badge/k6-6544BB)

A Kubernetes lab built around a Spring Boot exam results portal for 1,000 synthetic students. I tested how the portal handles pod failures and whether CPU-based autoscaling improves response times under load.

**At 60 peak virtual users, six k6 runs completed 578,701 HTTP requests with zero HTTP failures.** Adding a third replica coincided with slower responses at the 99th percentile in two trials. Two fixed replicas delivered more consistent tail latency for this workload.

[Run locally](#run-locally) · [Architecture](#architecture) · [Benchmark results](#benchmark-results) · [Experiment guide](WORKSHOP_INSTRUCTIONS.md)


## Application Preview

| Student Portal | Examination Result |
|:---:|:---:|
| ![Student Portal](docs/images/portal.png) | ![Examination Result](docs/images/result.png) |

## Architecture

```mermaid
flowchart TD
    Browser[Browser] --> Svc[API Service]
    K6[k6 load job] --> Svc
    Svc --> API[Spring Boot pods]
    API -->|Cache lookup and fill| Redis[(Redis)]
    API -->|Cache miss| PG[(PostgreSQL)]
    MS[Metrics Server] -->|CPU utilization| HPA[Horizontal Pod Autoscaler]
    HPA -->|Desired replicas| Deploy[API Deployment]
    Deploy -->|Manages| API
    Prom[Prometheus] -->|Scrapes metrics| API
    Graf[Grafana] -->|Queries| Prom
```

The diagram shows the Kubernetes experiment. The API validates the student number and demo code, checks Redis, and queries PostgreSQL on a cache miss. Cached scores expire after five minutes. Metrics Server supplies CPU data for scaling. Prometheus and Grafana provide a separate monitoring path.

## Benchmark results

I ran three paired trials on one local Minikube node. Each pair used the same four-minute k6 workload, first with two fixed replicas and then with the Horizontal Pod Autoscaler (HPA) allowed to use two to five replicas. The CPU target was 55% of the 200m request per API pod.

| Metric at 60 peak virtual users | Fixed | HPA enabled |
|---|---:|---:|
| Requests per second | 404.43 | 400.11 |
| P95 response time | 6.64 ms | 6.42 ms |
| P99 response time | 11.15 ms | 71.33 ms |
| HTTP failures | 0 | 0 |

Latency and throughput are medians of three run-level measurements. Failure counts are totals. The median P95 improved by 3.31% with HPA, while median throughput fell by 1.07%.

| Trial | HPA peak CPU | Ready API pods | Fixed P99 | HPA P99 |
|---|---:|---|---:|---:|
| 1 | 61% | 2 → 3 → 2 | 11.15 ms | 88.99 ms |
| 2 | 62% | 2 → 3 → 2 | 11.76 ms | 71.33 ms |
| 3 | 59% | 2 throughout | 10.92 ms | 12.01 ms |

**What I learned.** The third pod became ready about 21 and 10 seconds after the respective scale-up decisions. The aggregate logs cannot establish whether the slow requests occurred during startup. Run order, cache state and contention on the shared node could also affect the results. I would keep two replicas for this local workload and collect timestamped latency data before tuning the scaling policy.

[Trial design](docs/experiments/11b-hpa-60vu.md) · [Median comparison](docs/experiments/12-performance-comparison.md) · [Means and sample deviations](evidence/task11b/statistical-analysis-60vu.md)


## Monitoring and Infrastructure

### Grafana Dashboard

![Grafana Dashboard](docs/images/grafana.png)

<details>
<summary>View Kubernetes deployments, pods and services</summary>

![Kubernetes Deployment](docs/images/kubernetes.png)

</details>

## Run locally

Use a fresh checkout with Java 21, Maven, Docker Compose v2, Git and OpenSSL. Run these commands from the repository root with Docker running. Compose starts the portal, PostgreSQL and Redis. No AWS account or Kubernetes cluster is needed for this quick start.

### 1. Build and start

```bash
(
  set -e
  git check-ignore -q .env || { echo 'Ensure .env is ignored before continuing.'; exit 1; }
  if [ ! -e .env ]; then
    umask 077
    set -C
    db_password=$(openssl rand -hex 20)
    demo_password=$(openssl rand -hex 8)
    printf 'DB_PASSWORD=%s\nDEMO_PASSWORD=%s\n' "$db_password" "$demo_password" > .env
  fi
  mvn -B clean verify
  docker build -t cloudscale:v1 .
  docker compose up -d
  docker compose ps
)
```

Keep the generated credentials private and reuse them while the database volume exists. The shared access code is intended for synthetic data in a local lab.

### 2. Verify a result

Once the services are ready, run the smoke test.

```bash
bash tests/smoke.sh
```

Open [the results portal](http://127.0.0.1:18080), enter student number **42** and use the value of `DEMO_PASSWORD` from your local `.env`. The expected score is **82**.

### 3. Stop the local services

```bash
docker compose down
```

## Kubernetes experiments

Follow [workshop tasks 6–11](WORKSHOP_INSTRUCTIONS.md) to prepare the local `cloudscale` Minikube context, namespace, application, monitoring stack and API HPA. Confirm that two API replicas are ready, the HPA range is 2–5 and no other load test is active.

- **Self-healing** — I deleted an API pod and verified that Kubernetes restored two ready replicas. A separate monitored recovery run recorded 600 successful requests out of 600.
- **Observability** — The [ServiceMonitor](k8s/scrape.yaml) and [Grafana dashboard](monitor/dashboard.json) expose application and cluster behavior during the tests.
- **Autoscaling** — The [paired runner](tests/cloudscale_bench_v2.py) temporarily caps the HPA at two pods for each fixed run, then restores its five-pod maximum. Each trial writes to a separate directory and refuses to reuse a trial number.

To generate a new three-pair dataset in a fresh checkout, use Python 3.8+ and kubectl. This changes the local cluster and takes roughly 40–50 minutes.

```bash
(
  set -e
  kubectl --context cloudscale -n cloudscale get hpa api
  for trial in 1 2 3; do
    python3 tests/cloudscale_bench_v2.py --vus 60 --trial "$trial"
  done
  python3 tests/analyze_task11b.py --vus 60 --trials 3
)
```

The analyzer reads local k6 logs and replica samples. Raw trial folders stay local. The published reports above contain the original results. The analyzer prints means and sample deviations. The primary comparison uses medians to show how the choice of summary affects interpretation.

## Repository guide

| Path | Purpose |
|---|---|
| [src/](src/) and [seed.sql](seed.sql) | Spring Boot API, browser form, tests and synthetic scores |
| [compose.yaml](compose.yaml) and [Dockerfile](Dockerfile) | Local services and API image |
| [k8s/](k8s/) | Application, scaling and load-test manifests |
| [monitor/](monitor/) | Helm values and dashboard configuration |
| [tests/](tests/) | Smoke checks, k6 workloads, recorders and analysis scripts |
| [docs/experiments/](docs/experiments/) | Experimental setup, measurements and limitations |


## Progressive Delivery and Automatic Rollback

Implemented canary deployments using Argo Rollouts with
automated application-level validation.

| Experiment | Outcome |
|---|---|
| Healthy canary promotion | v1 → v2 |
| Automated validation | 3/3 successful |
| Faulty candidate detection | Successful |
| Automatic deployment abort | Successful |
| Stable service observations | 152 |
| Failed observations | 0 |
| Final stable release | v2 |

The experiment demonstrated automatic protection of the
stable release when a candidate failed business-level
validation. The desired configuration was then restored
to the verified stable version.

### Experiment documentation

- [Canary Deployment](docs/experiments/13-canary-deployment.md)
- [Automatic Rollback](docs/experiments/14-automatic-rollback.md)


## Continuous Integration with Jenkins

Implemented a Jenkins pipeline for automated application
testing and Docker image creation.

| Pipeline Stage | Implementation |
|---|---|
| Source checkout | GitHub |
| Automated testing | Maven and JUnit |
| Container build | Docker |
| Image versioning | Git commit and build number |
| Build trigger | SCM polling every five minutes |
| Kubernetes deployment | Optional, manually controlled |

![Jenkins Pipeline](docs/images/jenkins-pipeline.png)

[Pipeline documentation](docs/experiments/15-jenkins-pipeline.md)


## Centralized Logging

Integrated Grafana Loki with Kubernetes application
replicas for centralized log collection and analysis.

| Metric | Result |
|---|---|
| Log backend | Grafana Loki |
| Query language | LogQL |
| Application pod coverage | 2/2 |
| Log entries retrieved | 160 |
| Ingestion status | HTTP 204 |
| Memory usage | 100 MiB |

Application logs were collected using a Python-based
snapshot collector and explored through Grafana.

![Grafana Loki](docs/images/grafana-loki.png)

[Centralized logging experiment](docs/experiments/16-centralized-logging.md)

## Next steps

- Validate parameterized Kubernetes deployment through Jenkins.
- Evaluate an optional short-lived AWS deployment using Terraform, ECR and EC2.

The repository includes starter files for these stages. The results reported here cover the local experiments only.

## Project background

I developed this M.E. Cloud Computing portfolio project from a guided CloudScale lab inspired by the [DevOps University Workshop](https://github.com/Darshanbc/DevOps_University_Workshop). My work included running the recovery experiments, adapting the benchmark workflow for configurable paired trials, preserving separate evidence, and analyzing the performance trade-offs.
