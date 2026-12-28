# CloudScale

A hands-on experiment in scaling a Spring Boot results portal and recovering from failed deployments. All marks are synthetic.

**Start with [the step-by-step workshop](WORKSHOP_INSTRUCTIONS.md).** Tasks 1–16 run locally. Tasks 17–21 are optional and use billable AWS resources. Read the cleanup procedure before provisioning.

## Run locally

Requires JDK 21, Maven, Docker with Compose and OpenSSL. From the project root in Bash, create the lab secrets once.

~~~bash
(umask 077
 set -C
 printf 'DB_PASSWORD=%s\nDEMO_PASSWORD=%s\n' "$(openssl rand -hex 20)" "$(openssl rand -hex 8)" > .env)
mvn clean verify
docker build -t cloudscale:v1 .
docker compose up -d
bash tests/smoke.sh
~~~

Open http://127.0.0.1:18080 and use the DEMO_PASSWORD value in your local .env. Stop with `docker compose down`.

## Architecture

~~~mermaid
flowchart TD
  J[Jenkins] --> D[Docker image]
  D --> K[Minikube deployment]
  L[k6 job] --> S[API Service]
  S --> P[Spring Boot pods]
  K --> P
  H[Horizontal Pod Autoscaler] --> K
  P --> R[Redis]
  P --> B[PostgreSQL]
  M[Prometheus] -->|scrapes| P
  G[Grafana] --> M
~~~

## Experiment record

Replace the blanks with measured values and attach redacted evidence before publishing. Describe any trial that failed and explain why.

| Condition | Median p95 | Throughput | Error rate | Peak pods |
|---|---|---|---|---|
| Two fixed replicas | | | | |
| CPU autoscaling | | | | |

- Machine, commit and workload settings —
- Pod replacement time and failed canary result —
- Original extension and measured effects —
- AWS resources actually tested, teardown and costs, if any —
- Limitations and next experiment —

Adapted as a practice project inspired by the [university DevOps workshop](https://github.com/Darshanbc/DevOps_University_Workshop). The local cluster is a single node. Credentials are shared demo secrets. Use synthetic data only.
