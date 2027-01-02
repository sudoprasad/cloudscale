# Centralized Logging using Grafana Loki

## Objective

Centralize application logs from multiple Kubernetes
replicas and enable log exploration through Grafana.

## Configuration

| Component | Configuration |
|---|---|
| Logging backend | Grafana Loki 3.5.0 |
| Visualization | Grafana 12.0.0 |
| Environment | Minikube |
| Namespace | monitoring |
| Application replicas | 2 |
| Collection method | Python-based batch ingestion |
| Query language | LogQL |

## Experimental Results

| Metric | Result |
|---|---:|
| HTTP ingestion status | 204 |
| API pod coverage | 2/2 |
| Retrieved log entries | 160 |
| INFO entries | 6 |
| WARN entries | 2 |
| ERROR entries | 0 |
| Loki CPU consumption | 13m |
| Loki memory consumption | 100 MiB |

## Resource Comparison

| Resource | Before | After |
|---|---:|---:|
| Node CPU | 331m | 350m |
| Node memory | 4378 MiB | 4538 MiB |
| Memory utilization | 55% | 57% |

Node-level measurements include unrelated workloads.

## LogQL Queries

All application logs:

    {app="api"}

Warning logs:

    {app="api"} |= "WARN"

Error logs:

    {app="api"} |= "ERROR"

Log volume by pod:

    sum by (pod) (count_over_time({app="api"}[15m]))

## Findings

- Centralized logs were retrieved from both API replicas.
- Grafana enabled application and pod-level filtering.
- The collected snapshot contained no ERROR-level entries.
- Loki operated within the available local cluster resources.

## Limitations

- Batch ingestion rather than continuous collection.
- Ingestion timestamps were assigned by the Python script.
- Repeated snapshots may contain duplicate log entries.
- Temporary storage without production-grade persistence.
- Single-node Kubernetes environment.

## Future Enhancement

Implement continuous log collection using Grafana Alloy.
