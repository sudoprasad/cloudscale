# Jenkins CI Pipeline Automation

## Objective

Automate source code integration, application testing
and Docker image creation using Jenkins.

## Technology Stack

| Component | Technology |
|---|---|
| CI/CD Server | Jenkins 2.580.3 |
| Source Control | GitHub |
| Build Tool | Maven |
| Runtime | Java 21 |
| Containerization | Docker |
| Deployment Target | Minikube |
| Testing | JUnit |
| Trigger | SCM Polling |

## Pipeline Stages

1. Checkout source code from GitHub.
2. Execute Maven clean verify.
3. Publish JUnit test reports.
4. Build a Docker image.
5. Tag the image using the Git commit and build number.
6. Optionally deploy to local Kubernetes.

## Initial CI Results

| Metric | Result |
|---|---|
| Git commit | 911613af38cf |
| Jenkins build | 1 |
| Docker image | cloudscale:911613af38cf-1 |
| JUnit reports | Generated |
| Docker build | Successful |
| Deployment | Intentionally skipped |

## Automated Integration

SCM polling is configured to check the main branch
approximately every five minutes.

Schedule: H/5 * * * *

New commits automatically trigger testing and
Docker image creation while Jenkins is running.

## Deployment Strategy

Kubernetes deployment is controlled through the
DEPLOY Boolean parameter, which defaults to false.

The Jenkinsfile includes deployment readiness checks
and a rollback attempt if the rollout fails.

The deployment stage has not been experimentally
validated in this exercise.

## Security

- Jenkins listens on localhost.
- No public webhook is required.
- Builds use the trusted main branch.
- Credentials are excluded from source control.
