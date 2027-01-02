# Automatic Canary Abort and Rollback

## Objective

Evaluate the ability of Argo Rollouts to detect a faulty
application release and protect the stable deployment.

## Experimental Configuration

| Parameter | Value |
|---|---|
| Environment | Minikube |
| Controller | Argo Rollouts |
| Stable release | v2 |
| Faulty candidate | bad |
| Desired replicas | 2 |
| Canary weight | 50% |
| Observation period | 20 seconds |
| Failure limit | 0 |
| Validation endpoint | /api/check |

## Failure Injection

The RELEASE_NAME environment variable was changed to bad.

The candidate intentionally failed application-level
validation while remaining capable of passing Kubernetes
infrastructure health checks.

## Results

| Metric | Result |
|---|---|
| Candidate analysis | Failed |
| Automatic abort | Successful |
| Temporary rollout phase | Degraded |
| Stable version protected | v2 |
| Successful service observations | 152 |
| Failed service observations | 0 |
| Sample success rate | 100% |
| Final ready replicas | 2/2 |
| Final rollout phase | Healthy |

## Recovery Behaviour

Argo Rollouts automatically aborted the faulty deployment,
scaled down the candidate ReplicaSet and restored stable
serving capacity.

The desired configuration was subsequently restored to
v2 to return the Rollout to a Healthy state.

## Key Findings

- Application-level validation detected an intentional defect.
- Automated analysis prevented promotion of the faulty release.
- The stable endpoint returned valid responses throughout
  all 152 sampled observations.
- The independent API deployment remained operational.

## Limitations

- Single-node Kubernetes environment.
- Synthetic application failure.
- Release changes simulated through environment variables.
- Periodic monitoring cannot establish uninterrupted availability.
- Stable-service monitoring does not measure all traffic
  reaching the candidate.

## Reproduction

After completing the healthy v2 canary deployment:

    bash tests/set-release.sh bad

Observe the failed AnalysisRun and automatic abort.

Restore the desired configuration:

    bash tests/set-release.sh v2

Verify the stable endpoint:

    bash tests/check-release.sh stable
