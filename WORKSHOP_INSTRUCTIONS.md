# CloudScale | Hands-on workshop

**Build, deploy and measure a university results portal**  
M.E. Cloud Computing · Individual project · 5 local sessions and 1 optional AWS session

**Start here.** Extract the companion ZIP. Open the CloudScale folder in your editor and a Bash terminal in that folder. You have all the source code, including hidden files. No instructor account, prebuilt AMI, private repository or existing cluster is required. Use the tasks as milestones. Run one block at a time and stop at any failed checkpoint. Keep AWS closed until Task 17.

**Research question** — When results are published, how do two fixed replicas and CPU-based scaling compare in response time, throughput and errors? Can a new version pass a health check but still return an incorrect result?

| Session | Tasks | Deliverable | AWS spend |
|---|---|---|---|
| 1 | 1–5 | Working portal, tests and Git repository | $0 |
| 2 | 6–8 | Kubernetes deployment and measured pod recovery | $0 |
| 3 | 9–12 | Dashboard, baseline and autoscaling experiment | $0 |
| 4 | 13–14 | Canary release, failure detection and recovery | $0 |
| 5 | 15–16 | Jenkins automation and optional Loki logs | $0 |
| 6 | 17–21 | Optional AWS deployment and verified teardown | Usage based |
| Finish | 22–23 | Evidence, conclusions and local cleanup | $0 after AWS cleanup |

## Architecture and cost choices

In the local lab a browser reaches one pod via port forwarding. For the benchmark, a k6 Job **inside** Kubernetes sends requests through the API Service to all ready pods. The API checks Redis first and queries PostgreSQL on a miss. The HPA reads CPU measurements from Metrics Server. Prometheus collects application metrics separately for Grafana. A second, isolated Argo Rollout demonstrates a failed release without corrupting the benchmark.

| Capability | Local implementation | Optional AWS implementation |
|---|---|---|
| Compute | Minikube, 2–5 API pods | One Ubuntu EC2 instance with Compose |
| Delivery | GitHub, Jenkins, Docker, Minikube image load | Terraform, private ECR, SSH transfer |
| Data | Disposable PostgreSQL and Redis | Containers on the same EC2 host |
| Access | ClusterIP and localhost | SSH tunnel, port 22 from your IP only |
| Reliability | Pod replacement, autoscaling, canary analysis | Single-host smoke test only |

This edition deliberately omits paid EKS, RDS, NAT gateways, ALB and managed Redis. A single laptop cannot demonstrate Availability Zone resilience. Do not claim EKS, production authentication, guaranteed zero downtime or AWS autoscaling from this lab. All records are fake. The access code is shared across the class dataset. Keep the app private.

**Verification scope** — The supplied app passed three Maven tests and a direct PostgreSQL 16 and Redis 7 smoke test. Compose configuration, Kubernetes resource schemas, Helm rendering and shell syntax were checked. Docker containers, the cluster, Jenkins and AWS were not run end to end here. The Terraform provider initialized, but this build environment blocked its local socket during validation. Run Task 18’s validate and plan before considering any apply. All performance and recovery figures in your report must come from your own runs.

## Task 1. Prepare your laptop

Use Bash on macOS, Linux or Ubuntu under WSL2. On Windows, keep the project under your Linux home directory and enable WSL integration in Docker Desktop. Run the commands in WSL. Use one Docker engine throughout. A laptop with 16 GB RAM and 20 GB free disk is convenient. On an 8 GB laptop, use the reduced path in Task 6.

On macOS with Homebrew, install the local tools below. Skip tools already installed. Start Docker Desktop and wait until the engine is ready.

~~~bash
brew install --cask docker-desktop
brew install --cask temurin@21
brew install git maven minikube kubectl helm jq python
open -a Docker
export JAVA_HOME=$(/usr/libexec/java_home -v 21)
export PATH="$JAVA_HOME/bin:$PATH"
~~~

On Ubuntu 24.04, install the base tools below. Use [Docker Engine with Compose](https://docs.docker.com/engine/install/ubuntu/) or [Docker Desktop](https://docs.docker.com/desktop/), [kubectl](https://kubernetes.io/docs/tasks/tools/), [Minikube](https://minikube.sigs.k8s.io/docs/start/) and [Helm](https://helm.sh/docs/intro/install/) for your architecture. For a standalone Docker Engine use a trusted local user with Docker access. Docker engine access is highly privileged.

~~~bash
sudo apt-get update
sudo apt-get install -y openjdk-21-jdk maven git curl jq openssl python3 unzip
~~~

**Verify in your project directory.** Maven must show Java 21. Docker must show a server as well as a client. Use Compose v2 syntax. Do not run these project commands with sudo.

~~~bash
pwd
ls -a
java -version
javac -version
mvn -v
docker version
docker compose version
minikube version
kubectl version --client
helm version
git --version
jq --version
python3 --version
~~~

If Maven reports another Java version, fix JAVA_HOME and reopen the terminal. If Docker cannot connect, start the engine. Do not spend time on AWS credentials yet.

## Task 2. Understand and initialize your own repository

Each lab introduces another folder. To build manually, start in a new folder and copy the indicated files from the extracted reference as you reach each task, preserving directory paths and hidden files. For the guided route, work directly in the extracted folder.

| Files | Purpose |
|---|---|
| `pom.xml` and `src/` | Java 21, Spring Boot, web form, API and three tests |
| `seed.sql` | Creates 1,000 synthetic marks in PostgreSQL |
| `Dockerfile`, `.dockerignore`, `compose.yaml` | Container packaging and local data services |
| `k8s/`, `lab.sh` | Kubernetes resources and local command shortcuts |
| `tests/`, `monitor/` | Functional checks, traffic generator, Grafana and Loki |
| `Jenkinsfile` | Build, test, tag and optional local deploy |
| `infra/` | Optional Terraform lab and ECR publication script |

~~~bash
git init -b main
git status --short
mkdir -p .local evidence
git check-ignore .env infra/terraform.tfstate .local/test
~~~

Expect all three paths to be ignored. If hidden files are missing, extract the archive again. Generate two random hexadecimal secrets once. Do not regenerate them while existing database volumes are in use.

~~~bash
(umask 077
 set -C
 printf 'DB_PASSWORD=%s\nDEMO_PASSWORD=%s\n' "$(openssl rand -hex 20)" "$(openssl rand -hex 8)" > .env)
chmod 600 .env
git status --short --ignored | grep .env
~~~

Expected output includes `!! .env`. Do not commit or screenshot the secrets. The database password stays separate from the access code. Use the supplied Compose file only with the generated values. Keep only these two generated lines in the file. The smoke test reads it as shell input.

## Task 3. Build and inspect the application

Open `src/main/java/in/cloudscale/Results.java`. Follow the request from `POST /api/result` through the password check, range check, Redis key, SQL query and five-minute cache entry. Then read `seed.sql`. Student 42 gets 40 + (42 mod 61) = 82. The web page lives in `src/main/resources/static/index.html`.

~~~bash
mvn -B clean verify
ls -lh target/results.jar
~~~

**Checkpoint** — Three tests pass and Maven reports BUILD SUCCESS. The tests use mocked data services. No running DB is required yet.

**Practice exercise** — In `ResultsTest.java` temporarily change the valid release expectation from true to false. Run `mvn test` and identify the failure. Undo that edit in your editor and rerun `mvn clean verify`. Never deploy the intentionally failing test.

## Task 4. Run the complete app locally

The Dockerfile packages the tested JAR. Compose starts PostgreSQL and Redis, waits for health checks and then starts the API. Only the API binds to localhost. Do not expose the DB or Redis ports.

~~~bash
docker build -t cloudscale:v1 .
docker compose config --quiet
docker compose up -d
docker compose ps
bash tests/smoke.sh
~~~

Open [the portal](http://127.0.0.1:18080). Read DEMO_PASSWORD privately from `.env`. Try student 43 twice. Expect **83**, first MISS then HIT if the key was cold. The smoke test already warms student 42. Try a wrong password. It should fail.

~~~bash
curl -fsS http://127.0.0.1:18080/actuator/health/readiness
curl -fsS http://127.0.0.1:18080/api/check
docker compose exec -T db psql -U results -d results -c 'SELECT count(*) FROM marks'
docker compose exec -T redis redis-cli TTL score:42
~~~

Expect UP, a JSON response with ok true, 1,000 rows and a positive TTL immediately after lookup. A TTL of −2 means the key has expired or is absent. If startup fails, inspect `docker compose logs --tail=60 api db redis`. The seed runs on the first initialization of the database volume. To reset **only this disposable Compose database**, use `docker compose down -v` and start it again.

**Save** a screenshot of the result page with the password field empty or masked. Stop the stack to free memory.

~~~bash
docker compose down
~~~

## Task 5. Publish your first milestone and practice a pull request

Create an empty GitHub repository called `cloudscale` without an auto-generated README. Use your GitHub user name below. Review the files before committing. If Git needs an identity, set git config user.name and user.email for this repository.

~~~bash
git add .
git diff --cached --stat
git diff --cached --name-only
git commit -m "Build CloudScale results portal and lab infrastructure"
git remote add origin https://github.com/YOUR_USERNAME/cloudscale.git
git push -u origin main
git switch -c feature/result-page
~~~

Change the page heading to “Semester examination results”. Run the tests, then publish the branch.

~~~bash
mvn -B clean verify
git add src/main/resources/static/index.html
git commit -m "Clarify the semester results heading"
git push -u origin feature/result-page
~~~

Open a pull request into your own main branch. Review and merge it. Use your own repository for the Jenkins exercise. Keep all credentials out of Git.

~~~bash
git switch main
git pull --ff-only
mvn -B clean verify
docker build -t cloudscale:v1 .
~~~

For offline practice, skip the remote commands and merge your local branch with `git switch main` then `git merge feature/result-page`. Jenkins SCM checkout later needs a repository it can read.

## Task 6. Create an isolated local Kubernetes cluster

Give Docker enough CPU and RAM for the profile. Use the default supported Kubernetes version selected by a current Minikube and a compatible kubectl. The profile name keeps this project separate from other clusters.

~~~bash
minikube start -p cloudscale --driver=docker --cpus=4 --memory=6144
minikube -p cloudscale addons enable metrics-server
kubectl --context cloudscale get nodes
kubectl --context cloudscale create namespace cloudscale
minikube -p cloudscale image load cloudscale:v1
minikube -p cloudscale image ls | grep cloudscale
. ./lab.sh
~~~

**In every new terminal** open the project root and run `. ./lab.sh`. This defines `k` for the cloudscale namespace and `km` for monitoring, both targeting only the cloudscale context. If the namespace already exists, continue. Check `kubectl config current-context` before any independent commands.

**Low-memory path** — Try `--cpus=2 --memory=3584` in the start command instead. Set maxReplicas to 3 in `k8s/hpa.yaml`. Skip Tasks 9 and 16 and stop Jenkins during performance runs. Inspect the HPA and k6 logs directly. Before Task 13 scale the standard deployment to zero with `k scale deployment api --replicas=0` after removing the HPA. Restore it to two after Task 14. If Docker cannot reserve enough memory, finish Compose first and run the Kubernetes labs on a larger machine.

## Task 7. Deploy the database, cache and API

Review `k8s/data.yaml`. The lab uses disposable data so replacement of the database pod reseeds the sample rows. The environment file stays on your laptop. The Kubernetes Secret is scoped to this namespace. Anyone allowed to read Secrets there can read the values.

~~~bash
. ./lab.sh
k create secret generic lab --from-env-file=.env --dry-run=client -o yaml | k apply -f -
k create configmap seed --from-file=seed.sql --dry-run=client -o yaml | k apply -f -
k apply -f k8s/data.yaml
k rollout status deployment/db --timeout=240s
k rollout status deployment/redis --timeout=240s
k exec deployment/db -- psql -U results -d results -c 'SELECT count(*) FROM marks'
k apply -f k8s/api.yaml
k rollout status deployment/api --timeout=300s
k get pods,svc -o wide
k get endpointslices -l kubernetes.io/service-name=api
~~~

Expect two ready API pods and one each for PostgreSQL and Redis. Look at the startup, liveness and readiness checks in the manifest. Startup allows time for the JVM to initialize. Liveness concerns the running process. Readiness includes the two data services.

**Terminal A** — Keep this running for the browser check.

~~~bash
k port-forward service/api 18080:8080
~~~

**Terminal B** — Run `bash tests/smoke.sh` and open the portal again. Stop the forward with Ctrl+C before Task 8. Kubernetes port forwarding selects one pod, so it is unsuitable for measuring load distribution and can break if that pod disappears.

## Task 8. Measure self-healing

In one terminal observe changes with `k get pods -l app=api -w`. In another run the following block with no HPA installed. It selects one API pod by label, records the original replica IDs and waits for two ready replicas including a replacement.

~~~bash
. ./lab.sh
(
set -eu
victim=$(k get pods -l app=api -o jsonpath='{.items[0].metadata.name}')
k get pods -l app=api -o wide
start=$(date +%s)
k delete pod "$victim" --wait=false
for attempt in $(seq 1 150); do
  count=$(k get pods -l app=api -o json | jq --arg old "$victim" '[.items[] | select(.metadata.name != $old and .metadata.deletionTimestamp == null) | select(any(.status.conditions[]?; .type=="Ready" and .status=="True"))] | length')
  if [ "$count" -ge 2 ]; then
    echo "Two ready pods after $(($(date +%s)-start)) seconds"
    k get pods -l app=api -o wide
    exit 0
  fi
  sleep 2
done
echo "Recovery timed out"
exit 1
) | tee evidence/recovery.txt
~~~

**Checkpoint** — A different pod name appears. Repeat three times and record the median in your report. Rename the evidence file between trials. This measures replacement time, not user-visible downtime. To observe errors during recovery, repeat the deletion during a separate fixed-load run and retain its k6 error count.

## Task 9. Install Prometheus and Grafana

The Helm values retain three hours of metrics and disable several unnecessary components. The ServiceMonitor selects the Service labeled app=api. Check that the helm command is using the named local cluster.

~~~bash
. ./lab.sh
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install mon prometheus-community/kube-prometheus-stack \
  --version 72.6.2 --kube-context cloudscale -n monitoring --create-namespace \
  -f monitor/values.yaml --wait --timeout 12m
k apply -f k8s/scrape.yaml
km create configmap results-dashboard --from-file=dashboard.json=monitor/dashboard.json \
  --dry-run=client -o yaml | km apply -f -
km label configmap results-dashboard grafana_dashboard=1 --overwrite
km get pods
km get secret mon-grafana -o jsonpath='{.data.admin-password}' | openssl base64 -d -A
echo
km port-forward svc/mon-grafana 13000:80
~~~

Keep that terminal open. Visit [Grafana](http://127.0.0.1:13000), sign in as `admin` using the printed password and search Dashboards for **CloudScale | Results**. Leave the terminal password out of your captures. In Explore select Prometheus and run the query below after a minute.

~~~promql
up{namespace="cloudscale",service="api"}
~~~

Expect one series with value 1 per ready API pod. The dashboard displays request rate, p95 server latency, ready replicas, CPU, server errors and requests by pod. Request graphs need traffic. If empty, inspect `k get servicemonitor`, `k get svc api --show-labels`, and `km get pods`. Use a 15-minute time range.

## Task 10. Benchmark a fixed two-replica deployment

Open `tests/load.js`. k6 ramps from a few virtual users to 35, holds the peak for two minutes and ramps down. Each virtual user pauses 100 ms after a response and checks the actual score. New connections allow a Service to distribute traffic. Traffic stays inside your own local cluster.

~~~bash
. ./lab.sh
k get hpa
k scale deployment api --replicas=2
k rollout status deployment/api
k top pods
bash tests/run.sh fixed-1
~~~

The first command should report no HPA. If repeating after Task 11, remove it first using Task 12. Metrics Server can need a couple of minutes before `k top pods` works. The script runs for roughly four minutes plus image pull time. Use `k logs -f job/load` in a separate terminal for live progress. Raw k6 output and replica snapshots are in `evidence/`. A nonzero exit can mean your error target was missed. Keep that evidence.

**Record** http_reqs per second, http_req_duration p(95), http_req_failed, checks and peak ready replicas. Client p95 includes network time. Grafana measures the server side. Do not mix them.

## Task 11. Enable and prove horizontal scaling

~~~bash
. ./lab.sh
k apply -f k8s/hpa.yaml
k get hpa api
k describe hpa api
k top pods -l app=api
~~~

The deployment requests 200 millicores per API pod. A target of 55% corresponds to roughly 110 millicores per pod on average. Wait for numerical metrics and two ready pods at idle. This policy increases the pod count up to five within one node. It cannot add nodes.

**Terminal A** — `k get hpa api -w`  
**Terminal B** — Run the identical workload.

~~~bash
bash tests/run.sh scaled-1
k describe hpa api | tee evidence/hpa.txt
k get deployment api
~~~

Watch for a change in desired replicas, then ready replicas. The 90-second downscale stabilization window and metrics lag mean shrinkage takes time. Wait for the system to return to two before another run. Capture a dashboard screenshot covering the entire spike and recovery.

**No increase?** If CPU is unknown, fix Metrics Server or check the CPU requests. If utilization stays below target, increase PEAK in `k8s/load.yaml` from 35 to 60 for the next pair of runs. If pods are Pending, inspect `k describe pod POD_NAME` for CPU or memory pressure. Stop load with `k delete job load` if the machine struggles. Never direct the load generator at third-party services.

## Task 12. Compare results fairly

Repeat each condition at least three times with unique labels. Keep the image, peak, duration, CPU and memory settings constant. Alternate baseline and scaling runs. For comparable hot-cache results, warm the same students before each trial or report the cold-start effect explicitly. A five-minute TTL can expire during longer experiments.

~~~bash
. ./lab.sh
k delete hpa api --ignore-not-found
k scale deployment api --replicas=2
k rollout status deployment/api
k get pods -l app=api
~~~

Use `bash tests/run.sh fixed-2`, then repeat Task 11 as `scaled-2`. Repeat for trial 3. Remove the HPA again before continuing. Stop any extra load tests.

**Optional Redis comparison** — With exactly two pods and no HPA, run `k set env deployment/api CACHE_ON=false`, wait for rollout, and run `bash tests/run.sh cache-off`. Restore `k set env deployment/api CACHE_ON=true`, wait, then run `bash tests/run.sh cache-on`. This bypasses cache reads and writes. Readiness still requires Redis. A small local indexed table may be as fast as Redis. Report what happened.

| Condition | k6 p95 ms | Requests/s | Failed % | Peak ready pods | Time to 3 ready |
|---|---|---|---|---|---|
| Two fixed, median of 3 | | | | | N/A |
| HPA, median of 3 | | | | | |
| Fixed, cache off | | | | | N/A |
| Fixed, cache on | | | | | N/A |

Compute p95 improvement as 100 × (fixed p95 − scaled p95) / fixed p95. A negative number is a valid result. Virtual users produce variable request rates, so compare throughput alongside latency. Discuss JVM warm-up, shared laptop CPU and database contention.

## Task 13. Deploy a healthy canary with Argo Rollouts

This exercise has its own Rollout, pods and Services named release, stable and candidate. It shares only the database, cache and lab secrets with the original deployment. Changing the release label simulates a new version without a second image build. The standard API remains independent.

~~~bash
. ./lab.sh
k delete hpa api --ignore-not-found
k delete job load --ignore-not-found
kubectl --context cloudscale create namespace argo-rollouts
curl -fsSL https://raw.githubusercontent.com/argoproj/argo-rollouts/v1.8.3/manifests/install.yaml -o .local/argo.yaml
openssl dgst -sha256 .local/argo.yaml
~~~

Expected SHA-256 for this manifest is `bb5398c2f7a5a9cfa5fe221ebef74bd248dd13aafdaf0fd215e6d93cd917bb5b`. Review the controller and its cluster permissions before installing. Use this only in the isolated local cluster. If the namespace already exists, omit its creation.

~~~bash
kubectl --context cloudscale -n argo-rollouts apply --server-side -f .local/argo.yaml
kubectl --context cloudscale -n argo-rollouts rollout status deployment/argo-rollouts --timeout=300s
k apply -f k8s/canary.yaml
k wait --for=jsonpath='{.status.phase}'=Healthy rollout/release --timeout=300s
check_release stable
~~~

Expect release v1. First creation establishes a baseline. Open a separate terminal to run `k get rollout release -w`. In your original terminal, define this helper. It verifies the name of the field before changing the value. Rerun the definition if you change shells.

~~~bash
set_release() {
  k patch rollout release --type=json -p="[
    {\"op\":\"test\",\"path\":\"/spec/template/spec/containers/0/env/4/name\",\"value\":\"RELEASE_NAME\"},
    {\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/env/4/value\",\"value\":\"$1\"}
  ]"
}
set_release v2
k get pods -l app=release -w
~~~

Once the new pod starts and the rollout progresses, press Ctrl+C to stop watching. With two replicas the first step aims for one candidate. Without a traffic router this is a replica proportion, not a guarantee of exactly 50% of requests. Argo pauses 20 seconds, then calls the candidate's `/api/check` three times, five seconds apart. Wait until analysis succeeds.

~~~bash
k get analysisruns
k get rollout release
check_release stable
~~~

**Checkpoint** — The latest AnalysisRun is Successful and stable returns v2 with ok true. Do not trigger the bad version until stable reports v2.

## Task 14. Prove an automatic abort

~~~bash
set_release bad
k get analysisruns -w
~~~

Wait for the newest run to fail and press Ctrl+C. This version is intentionally configured to return ok false from the synthetic check even while its health probe passes. The test models a business-level failure. You can inspect `check_release candidate` during the pause.

~~~bash
k get analysisruns --sort-by=.metadata.creationTimestamp | tee evidence/analysis.txt
k get rollout release -o jsonpath='{.status.phase}{"\n"}'
k get pods -l app=release
check_release stable
~~~

Expect a Failed analysis, a degraded rollout and a functioning stable v2 service. Distinguish a Failed result from Error. Error may indicate a missing candidate endpoint or DNS problem. Diagnose with `k describe analysisrun NAME` and `k get endpointslices`. The controller restores serving capacity to the stable version. The desired specification still says bad. Record the evidence, then restore it explicitly.

~~~bash
set_release v2
k get rollout release -w
~~~

Stop the watch once Healthy. Check `check_release stable` again. Free the extra resources after capturing evidence.

~~~bash
k delete -f k8s/canary.yaml
k scale deployment api --replicas=2
k rollout status deployment/api --timeout=300s
~~~

## Task 15. Automate the build and local release with Jenkins

Run Jenkins locally as the same trusted user who can access Docker and Minikube. This classroom setup gives jobs access to your local tools. Use your own reviewed code only, no public webhook, no builds of outside pull requests and no AWS profile in the Jenkins process. Start it before signing in to AWS and stop it before Task 17. For shared environments use a dedicated restricted agent.

1. Download a [Jenkins LTS WAR](https://www.jenkins.io/download/) compatible with your Java runtime and place it at `.local/jenkins.war`. Use the standalone WAR link and compare its checksum with the published checksum.
2. Check `command -v mvn docker minikube kubectl git`. All five commands must resolve in the shell starting Jenkins.
3. Start Jenkins, leaving the terminal open.

~~~bash
mkdir -p "$HOME/.cloudscale-jenkins"
export JENKINS_HOME="$HOME/.cloudscale-jenkins"
java -jar .local/jenkins.war --httpListenAddress=127.0.0.1 --httpPort=18081
~~~

4. Open [local Jenkins](http://127.0.0.1:18081). Unlock it using the password from `$HOME/.cloudscale-jenkins/secrets/initialAdminPassword`. Install suggested plugins. Verify Pipeline, Git and JUnit. Set a local admin password.
5. Select New Item → Pipeline. Enter `cloudscale-local`. Under Definition choose Pipeline script from SCM, Git, your own HTTPS repository URL, branch `*/main` and script path `Jenkinsfile`. Public read access needs no token. For a private repo use a read-only Jenkins credential and keep it out of the URL.
6. Save and click Build Now. First run registers the DEPLOY option. Confirm Verify and Build passed. The deployment stage is skipped by default.
7. Make a small visible page edit, test, commit and push it to your main branch through a reviewed PR. Choose Build with Parameters, enable DEPLOY and run it. The pipeline imports the commit-tagged image and replaces the API deployment. A stalled rollout triggers an undo attempt and fails the build.
8. Optionally enable Poll SCM on this trusted main branch with `H/5 * * * *`. Automated builds use DEPLOY false. Deployment remains a deliberate action. Avoid exposing your laptop to the internet.

~~~bash
. ./lab.sh
k get deployment api -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
k rollout history deployment/api
k port-forward svc/api 18080:8080
~~~

In another terminal run `bash tests/smoke.sh` and verify your heading in the browser. Stop the forward. Compare the image tag with the Jenkins build number and Git commit. Save the stage view. If the job cannot access Docker, launch Jenkins from the same terminal environment where Docker worked. Stop Jenkins with Ctrl+C when finished. The Jenkins stage handles deployment readiness. Argo's functional checks were a separate experiment.

## Task 16. Optional centralized log snapshot

The simplest investigation is `k logs -l app=api --prefix --tail=50`. For a Grafana log demo, deploy a disposable local Loki instance and send a snapshot from the API pods. This approach uses ingestion timestamps, keeps the original line text and avoids a permanent collection agent.

~~~bash
. ./lab.sh
km apply -f monitor/loki.yaml
km rollout status deployment/loki --timeout=240s
km port-forward svc/loki 13100:3100
~~~

From another terminal run `python3 monitor/logs.py`. Expect HTTP 204. Open Grafana → Connections → Data sources → Add data source → Loki. Use `http://loki.monitoring.svc.cluster.local:3100`, save and test. In Explore select Loki and query `{app="api"}` for the last 15 minutes. After saving the screenshot stop the forward and run `km delete -f monitor/loki.yaml`. This is a batch snapshot. Continuous collection with Grafana Alloy is a possible extension.

## Task 17. Decide whether to spend anything on AWS

**You can stop at $0 in AWS charges.** Skip to Task 22 if you lack credits, permissions, a suitable subnet or a personal lab account. To show Terraform skills without deploying, install Terraform and run `terraform -chdir=infra init -backend=false` followed by `terraform -chdir=infra validate`. These two commands download the provider and check configuration without creating AWS infrastructure.

If you want the live AWS milestone, use Mumbai (ap-south-1) for one short session. Do not assume Free Tier eligibility. These are illustrative USD list prices before taxes and credits, checked on 28 December 2026. Verify them in [AWS Pricing Calculator](https://calculator.aws/) before applying.

| Component | Calculation for one hour | Approx. USD |
|---|---|---|
| One shared Linux t3.small | 1 × $0.0224 | 0.0224 |
| One public IPv4 | 1 × $0.005 | 0.0050 |
| 12 GB gp3 disk | 12 × $0.0912 / 730 | 0.00150 |
| Private ECR, example 0.5 GB | 0.5 × $0.10 / 730 | 0.00007 |
| **Approximate subtotal** | **One hour** | **0.029** |

Budget roughly **$0.03 for one hour** or **$0.044 for 90 minutes** under these assumptions. These estimates exclude extra transfers, taxes, unrelated usage, minimums and resources left behind. A full month of a standard-support EKS control plane alone at $0.10/hour would be about $73 for 730 hours, before compute. Do not leave this demo online as a portfolio link.

**Set guardrails before deployment.**

1. In Billing and Cost Management → Budgets, create a monthly cost budget, for example USD 1 for an otherwise empty lab account. Set actual alerts at 50% and 100% to your email. For existing accounts choose an appropriate account-wide budget. Billing data can lag. An alert does not stop spending.
2. Set a separate phone alarm for 45 minutes at apply time. Read Task 21 now. Keep your Terraform directory and state until cleanup is verified.
3. The instance bootstrap requests a shutdown after 90 minutes. Terraform configures instance-initiated shutdown to terminate and remove its root volume. This is a backup. Bootstrap can fail, a reboot can clear the timer, and ECR, the key and the security group still need cleanup. Stopping in the console is different from OS shutdown.
4. Use only a disposable account or an approved student sandbox. No root account, classroom tokens or long-lived keys in source code. If your sandbox blocks operations, do the local project or ask its administrator about the specific denied actions.

**Pricing sources** — [Mumbai EC2 and EBS price list CSV, large file](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/ap-south-1/index.csv) · [EC2](https://aws.amazon.com/ec2/pricing/on-demand/) · [EBS](https://aws.amazon.com/ebs/pricing/) · [IPv4](https://aws.amazon.com/blogs/aws/new-aws-public-ipv4-address-charge-public-ip-insights/) · [ECR](https://aws.amazon.com/ecr/pricing/) · [EKS](https://aws.amazon.com/eks/pricing/) · [Budget delays](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html)

## Task 18. Prepare the image, credentials and Terraform plan

Stop Jenkins and local port forwards. If desired, run `minikube stop -p cloudscale` to free memory. Install [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) and [Terraform CLI](https://developer.hashicorp.com/terraform/install) version 1.6 or newer. Open a fresh terminal in the repository root. Complete all local prep before starting the paid clock.

~~~bash
aws --version
terraform version
docker buildx version
git status --short
mvn -B clean verify
docker buildx build --platform linux/amd64 --load -t cloudscale:aws .
docker image inspect cloudscale:aws --format '{{.Architecture}}'
test -s .env && echo 'Lab secrets present'
~~~

Expected architecture is amd64, including on Apple Silicon laptops. This uses a prebuilt Java JAR, so the Dockerfile needs no architecture-specific build commands. Keep this image separate from the native Minikube image. Commit intended code changes first so the release tag matches your work. If you used a machine without GitHub earlier, the local Git commit from Task 5 is sufficient.

**Sign in.** Use an existing approved temporary-credential profile. For IAM Identity Center users, one initial setup is `aws configure sso --profile cloudscale` using the start URL and region from your organization, followed by `aws sso login --profile cloudscale`. If you already have a different profile, change the name below. For a sandbox that supplies temporary environment credentials, omit AWS_PROFILE and load the entire session as directed by your provider.

~~~bash
export AWS_PROFILE=cloudscale
export AWS_REGION=ap-south-1
export AWS_DEFAULT_REGION=ap-south-1
export AWS_PAGER=""
aws sts get-caller-identity
aws ec2 describe-subnets --filters Name=default-for-az,Values=true \
  --query 'Subnets[].{ID:SubnetId,VPC:VpcId,Zone:AvailabilityZone,Public:MapPublicIpOnLaunch}' --output table
~~~

Verify the account ID against the intended lab account independently. You need EC2 describe, launch and terminate, volume and network operations associated with instance launch, key-pair import/deletion, security-group and tag management, ECR repository management, authorization, push, pull and deletion. The template creates no IAM user or role. Do not switch to broader permissions just to fix a denial.

Choose an existing **public** subnet. In the VPC console open Subnets → your subnet → Route table. Verify an active `0.0.0.0/0` route to an Internet Gateway (igw-...), not a NAT gateway. A public IP flag alone is insufficient. If the default subnet list is empty, an approved existing public subnet also works. Do not create a NAT gateway for this lab. Confirm the chosen subnet belongs to the intended account and region.

Generate a dedicated key once. Use a passphrase and optionally an SSH agent. If this file already exists, verify it belongs to this lab or choose a different location consistently in the commands and script. Never overwrite a key.

~~~bash
mkdir -p "$HOME/.ssh"
test -e "$HOME/.ssh/cloudscale-lab" || ssh-keygen -t ed25519 -f "$HOME/.ssh/cloudscale-lab" -C cloudscale-lab
chmod 600 "$HOME/.ssh/cloudscale-lab"
curl -4fsS https://checkip.amazonaws.com
~~~

Enter your actual values. The example IP is a documentation placeholder. Use your current public IPv4 with /32, never open SSH globally. Keep the same shell through cleanup.

~~~bash
export TF_VAR_account='123456789012'
export TF_VAR_subnet_id='subnet-REPLACE'
export TF_VAR_ssh_cidr='203.0.113.15/32'
export TF_VAR_key_path="$HOME/.ssh/cloudscale-lab.pub"
terraform -chdir=infra init
terraform -chdir=infra fmt -check
terraform -chdir=infra validate
terraform -chdir=infra plan -out=lab.tfplan
terraform -chdir=infra show lab.tfplan
~~~

**Checkpoint** — Exactly four managed resources to add, zero changes, zero destroys. Expect a key pair, a security group with only SSH inbound from your /32, a dedicated empty private repository named cloudscale-results-lab and one Ubuntu 24.04 t3.small with a 12 GB encrypted gp3 root disk and standard CPU credits. Public Ubuntu AMIs are selected from Canonical's owner ID. State stays locally under `infra/`. Never commit plans, state, secret files or SSH keys. If a repository with that name already exists, do not import or delete it. Use a fresh isolated account or skip this demo.

## Task 19. Launch one server and verify the timer

**Paid usage begins here.** Set the 45-minute alarm. Apply only the exact saved plan you just reviewed. If anything fails after starting this step, inspect the state and proceed to Task 21 before leaving.

~~~bash
terraform -chdir=infra apply lab.tfplan
terraform -chdir=infra state list
IP=$(terraform -chdir=infra output -raw ip)
INSTANCE=$(terraform -chdir=infra output -raw instance)
KEY="$HOME/.ssh/cloudscale-lab"
aws ec2 wait instance-status-ok --instance-ids "$INSTANCE"
aws ec2 get-console-output --instance-id "$INSTANCE" --latest --query Output --output text | grep -A8 'BEGIN SSH HOST KEY FINGERPRINTS'
~~~

Compare the host fingerprint shown at first SSH connection with the instance system log. If the CLI output is delayed, use EC2 → Instance → Actions → Monitor and troubleshoot → Get system log. [AWS host key guidance](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/connection-prereqs-general.html). Do not bypass a mismatch.

~~~bash
ssh -i "$KEY" -o IdentitiesOnly=yes "ubuntu@$IP" 'cloud-init status --wait; sudo shutdown --show; sudo docker compose version'
aws ec2 describe-instance-attribute --instance-id "$INSTANCE" \
  --attribute instanceInitiatedShutdownBehavior \
  --query InstanceInitiatedShutdownBehavior.Value --output text
~~~

Confirm a future shutdown time, a working Docker Compose plugin and the word `terminate`. If the timer is missing, schedule it explicitly with `ssh -i "$KEY" "ubuntu@$IP" 'sudo shutdown -P +45 && sudo shutdown --show'`. If cloud-init failed, inspect `/var/log/cloud-init-output.log` on this host. If Docker or SSH remains unavailable, destroy before debugging further. Never add public ports for a workaround.

## Task 20. Publish to ECR and run through an SSH tunnel

Read `infra/publish.sh` before executing. The script checks the account, creates a unique Git-based image tag, signs Docker in to ECR, pushes, resolves the digest and pulls that exact image locally. It transfers the image over SSH to avoid placing AWS credentials on the VM. It sends only the Compose file, seed SQL and two generated lab secrets plus the image reference. It logs Docker out of the regional registry on exit. The EC2 host downloads PostgreSQL and Redis from Docker Hub.

~~~bash
bash infra/publish.sh
ssh -i "$KEY" "ubuntu@$IP" 'cd lab && sudo docker compose ps'
ssh -i "$KEY" -o ExitOnForwardFailure=yes -N -L 127.0.0.1:28080:127.0.0.1:18080 "ubuntu@$IP"
~~~

The last command stays open. In another terminal at the project root run the checks below.

~~~bash
bash tests/smoke.sh http://127.0.0.1:28080
curl -fsS http://127.0.0.1:28080/api/check
~~~

Visit [the tunneled EC2 portal](http://127.0.0.1:28080). Record a short demonstration and save the digest with account identifiers redacted. The browser reaches the remote host through SSH. Port 18080 is never open to the internet. Avoid load testing this small host. If startup fails, inspect `ssh -i "$KEY" "ubuntu@$IP" 'cd lab && sudo docker compose logs --tail=50 api'`. Close the tunnel with Ctrl+C and immediately finish Task 21.

## Task 21. Destroy and verify AWS resources

Use the same directory, backend, account and region. If the shell closed, restore Task 18's AWS and TF_VAR exports. Never delete local state first. The dedicated repository uses force_delete and will remove **all images in that lab repository**. The instance and its data are disposable.

~~~bash
aws sts get-caller-identity
terraform -chdir=infra state list
terraform -chdir=infra plan -destroy -out=cleanup.tfplan
terraform -chdir=infra show cleanup.tfplan
~~~

Review that **only** this lab's resources are listed. A partial apply or an expired VM can leave fewer than four. If the output is correct, apply that reviewed destruction plan.

~~~bash
terraform -chdir=infra apply cleanup.tfplan
terraform -chdir=infra state list
aws ec2 describe-instances --filters Name=tag:Project,Values=CloudScaleLab \
  Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down \
  --query 'Reservations[].Instances[].InstanceId' --output json
aws ec2 describe-volumes --filters Name=tag:Project,Values=CloudScaleLab --query 'Volumes[].VolumeId' --output json
aws ec2 describe-security-groups --filters Name=tag:Project,Values=CloudScaleLab --query 'SecurityGroups[].GroupId' --output json
aws ec2 describe-key-pairs --filters Name=tag:Project,Values=CloudScaleLab --query 'KeyPairs[].KeyName' --output json
aws ecr describe-repositories --query "repositories[?repositoryName=='cloudscale-results-lab'].repositoryName" --output json
~~~

**Done when** Terraform state lists nothing and each successful inventory command returns an empty array. AccessDenied is not proof of deletion. Check the Mumbai EC2 console for volumes, instances, public IPs and network interfaces associated with the demo, and the ECR console for the repository. A terminated record may stay visible temporarily. Check Billing again after reporting catches up.

If destroy fails, retain state, refresh expired credentials and retry a newly reviewed destroy plan. For a security-group dependency wait for termination and network interface cleanup first. If state is lost, use the exact instance ID, tags and repository name to identify only your own lab artifacts in the console. Terminate the instance, verify its volume was deleted, then remove the dedicated repository, security group and imported key pair. Never delete the shared VPC or subnet. If permissions prevent cleanup, contact the sandbox owner promptly with the IDs. After verification discard the two saved plan files. Retain your local SSH key only if needed for another run.

## Task 22. Make it an original portfolio project

Pick at least one change to own and test. A useful M.E. experiment is to compare the 55% threshold with 75% using the same peak, five-pod ceiling and three trials each. Change only `averageUtilization` in `k8s/hpa.yaml`, reapply it and record the median client p95, error rate and peak pods. Explain whether a faster response justified additional replicas. An alternative is to add per-subject marks, tests and a configurable Redis TTL, then measure the effect of cache expiry.

Create a short README with your own measurements. An example template is included. Do not claim the sample project was authored entirely by you. Explain your modifications, the workshop inspiration, the limits of the experiment and what you would change for production.

| Evidence | What to capture |
|---|---|
| Reproducibility | Git commit, CPU/RAM, software versions, k6 configuration |
| Functionality | Form, real smoke test, correct and rejected requests |
| Operations | Pod names before and after deletion, time to recovery |
| Scaling | Dashboard, HPA events, three repeated runs per condition |
| Releases | Jenkins stage view, successful analysis, aborted release, restored v2 |
| AWS if used | Redacted ECR digest, tunneled portal and teardown verification |

**Three-minute demo** — Spend 30 seconds on the problem and architecture, 30 on a result lookup, 45 on baseline versus HPA, 30 on a pod replacement, 30 on the failed canary and 15 on cost and limitations. Use short recorded clips for slow operations. Review every screenshot and log for credentials and personal data before pushing.

## Task 23. Clean up locally

Stop any running port forwards, Jenkins process and traffic jobs. Save your data first. Docker Compose volumes and the named Minikube cluster are disposable. Choose either stop for later or delete permanently.

~~~bash
docker compose down
minikube stop -p cloudscale
~~~

To resume later, use `minikube start -p cloudscale` and `. ./lab.sh`. For permanent deletion of **only this lab**, after saving your evidence, run the following instead.

~~~bash
minikube delete -p cloudscale
docker compose down -v
~~~

Local cleanup has no effect on AWS. If you used AWS, verify Task 21 separately.

## Troubleshooting at a glance

| Symptom | First check | Corrective action |
|---|---|---|
| Maven release 21 unsupported | `mvn -v` and `javac -version` | Select a full JDK 21, not only a runtime |
| Compose API exits | `docker compose logs api db` | Check DB password and seeded volume. Rebuild the JAR and image after source changes |
| Kubernetes ImagePullBackOff | `k describe pod NAME` | Load the exact native tag into the cloudscale profile. For external images check registry connectivity |
| CrashLoopBackOff | `k logs POD --previous` | Inspect DB, Redis and probe errors. Check `k get events --sort-by=.lastTimestamp` |
| Existing deployment still shows old code | `k rollout history deployment/api` | Use unique image tags and `k set image deployment/api api=cloudscale:NEW_TAG` after loading the new tag |
| No dashboard traffic | `k get endpointslices` and Prometheus up query | Run k6, wait for two scrapes and select the right time range |
| HPA unknown | `kubectl --context cloudscale top nodes` | Verify the metrics-server addon and API CPU requests |
| Canary never finishes | `k describe rollout release` | Inspect analysis, candidate endpoints and remaining node RAM |
| SSH timeout | Current public IP, /32, route and EC2 checks | If your IP changed update TF_VAR_ssh_cidr and review a fresh plan. Never open SSH globally |
| AWS auth expired | `aws sts get-caller-identity` | Renew the approved session in the original account and re-plan cleanup |

## Reference reading

- [Original university workshop](https://github.com/Darshanbc/DevOps_University_Workshop/blob/main/WORKSHOP_INSTRUCTIONS.md)
- [Minikube image commands](https://minikube.sigs.k8s.io/docs/commands/image/) and [Kubernetes CPU autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/)
- [Argo Rollouts analysis](https://argo-rollouts.readthedocs.io/en/stable/features/analysis/) and [web metrics](https://argo-rollouts.readthedocs.io/en/stable/analysis/web/)
- [Prometheus community charts](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack) and [Grafana k6 thresholds](https://grafana.com/docs/k6/latest/using-k6/thresholds/)
- [Jenkins Pipeline syntax](https://www.jenkins.io/doc/book/pipeline/syntax/) and [Amazon ECR authentication](https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html)
- [EC2 instance-initiated shutdown](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/Using_ChangingInstanceInitiatedShutdownBehavior.html) and [Terraform destroy](https://developer.hashicorp.com/terraform/cli/commands/destroy)

The supplied version pins make the lab reproducible. Recheck dependencies and container security updates before reusing it beyond a private, disposable exercise.
