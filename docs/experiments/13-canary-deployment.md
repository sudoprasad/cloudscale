# Canary Deployment using Argo Rollouts

## Objective

Validate progressive application delivery using automated
business-level health checks.

## Configuration

| Parameter | Value |
|---|---|
| Controller | Argo Rollouts v1.8.3 |
| Environment | Minikube |
| Stable release | v1 |
| Candidate release | v2 |
| Desired replicas | 2 |
| Initial canary weight | 50% |
| Pause duration | 20 seconds |
| Analysis interval | 5 seconds |
| Required measurements | 3 |
| Failure limit | 0 |
| Health endpoint | /api/check |

## Results

| Validation | Result |
|---|---|
| Initial stable release | v1 |
| Candidate analysis | Successful |
| Successful measurements | 3/3 |
| Final stable release | v2 |
| Available replicas | 2/2 |
| Previous ReplicaSet | Scaled to zero |
| Original API | Healthy |

## Implementation

The experiment uses an independent Rollout and separate
stable and candidate Kubernetes Services.

Release changes are simulated using the RELEASE_NAME
environment variable while retaining the same Docker image.

The controller evaluates the candidate using an inline
AnalysisTemplate before promoting it.

## Limitations

Without a dedicated traffic router, the configured canary
weight represents approximate replica distribution.
Exact request-level traffic distribution was not measured.

## Reproduction

After establishing the v1 baseline:

    bash tests/set-release.sh v2

Verify the AnalysisRun and stable service after promotion.
