# Deployment Tracker API

Deployment Tracker API is a simple HTTP service for recording application deployments and checking which version of a service is deployed in development, staging, or production environments.

## What it does

The service stores information about application deployments.

Each deployment record contains:
- service name
- application version
- environment

Example deployment record:

```json
{
  "service": "shop-api",
  "version": "v1.0.0",
  "environment": "production"
}
```

## Run

Install the required dependencies:

```bash
python3 -m pip install -r requirements.txt
```

Start the service:

```bash
./scripts/run.sh
```

## PORT

The service listens on PORT 8080 by default.

The PORT can be changed using the PORT environment variable.

Example:

```bash
PORT=5000 ./scripts/run.sh
```

The service will then be available at:

```text
http://localhost:5000
```

## Health Check

The service provides a health check endpoint:

```text
GET /healthz
```

Test it with:

```bash
curl http://localhost:8080/healthz
```

Expected response:

```json
{
  "status": "ok"
}
```

The health check returns HTTP status 200.

## API Endpoints

### GET /

Returns basic information about the service.

Example:

```bash
curl http://localhost:8080/
```

Expected response:

```json
{
  "service": "Deployment Tracker API",
  "status": "running"
}
```

### GET /healthz

Checks whether the application is running.

Example:

```bash
curl http://localhost:8080/healthz
```

### POST /deployments

Creates a new deployment record.

Example:

```bash
curl -X POST http://localhost:8080/deployments -H "Content-Type: application/json" -d "{\"service\":\"shop-api\",\"version\":\"v1.0.0\",\"environment\":\"production\"}"
```

### GET /deployments

Returns all deployment records.

Example:

```bash
curl http://localhost:8080/deployments
```

### GET /deployments/latest

Returns the latest deployment for a specific service and environment.

Example:

```bash
curl "http://localhost:8080/deployments/latest?service=shop-api&environment=production"
```

## Testing

Run the automated tests with:

```bash
./scripts/test.sh
```

Expected output:

```text
TESTS: 4/4
```

The project contains four automated tests.

The tests check:
- the health check endpoint
- creation of a deployment
- retrieval of the latest deployment
- validation of missing required fields

## Project Structure

```text
deployment-tracker-api/
├── app/
│   ├── __init__.py
│   └── main.py
├── scripts/
│   ├── run.sh
│   └── test.sh
├── tests/
│   └── test_api.py
├── .gitignore
├── README.md
└── requirements.txt
```

## Rollback

Argo CD deploys the `main` branch from the `k8s` folder into the default namespace. Automatic sync, pruning and self-healing keep the deployment aligned with Git. CI builds and publishes images, but does not deploy to the cluster.

To roll back a bad image, find the commit that changed the image and revert it:

```bash
git switch main
git pull --ff-only
git log --oneline -- k8s/deployment.yaml
git revert <image-bump-commit>
git push origin main
```

If reverting a merge commit, use `git revert -m 1 <merge-commit>` instead. Argo CD reconciles to the previous image within about three minutes. Do not use `kubectl rollout undo`: self-heal would restore the version declared in Git. The `app-secret` is created outside Git and is not managed by Argo CD.

## Monitoring

Start the app, Prometheus and Grafana locally:

```bash
docker compose -f monitoring/compose.yaml up -d --build
curl http://localhost:8080/metrics
```

Prometheus (http://localhost:9090) scrapes `app:8080/metrics`. Grafana (http://localhost:3000) provisions the dashboard from `dashboards/deployment-tracker.json`: request rate, 5xx error share, 95th percentile latency and availability. Local access only; do not expose this anonymous Grafana to the internet.

## Infrastructure as code

```bash
cd infra
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
curl "$(terraform output -raw healthz_url)"
terraform destroy
```

The Docker provider creates an image, network and container. The provider version and release archive checksums are pinned in the lock file. State and the provider cache are never committed. Use `-var host_port=9091` if port 8080 is busy. Run the monitoring stack and Terraform separately to avoid port conflicts.

## Final demo: deploy to Kubernetes

Prerequisites: Docker running, kind, kubectl, Terraform >= 1.10 and Argo CD installed in the local cluster. For Argo CD installation follow the pinned, checksum-verified [Week 10 lab](https://github.com/inf345/inf345-week10-lab). Use the full installation if you want its browser UI. Confirm your current context is your local demo cluster before running commands.

```bash
git switch main
git pull --ff-only
kind get clusters
kubectl config current-context
kubectl get nodes
# If there is no local cluster yet: kind create cluster --name inf345
kubectl -n argocd get pods
# Only if app-secret is missing:
kubectl get secret app-secret >/dev/null 2>&1 || \
  kubectl create secret generic app-secret --from-literal=API_KEY="$(openssl rand -hex 16)"
kubectl apply -f argocd/application.yaml
kubectl -n argocd get application mine -w
```

Wait for Synced and Healthy, then in another terminal:

```bash
kubectl rollout status deployment/mine --timeout=180s
kubectl get pods -l app=mine
kubectl get svc mine
kubectl get deployment mine -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
kubectl get --raw /api/v1/namespaces/default/services/mine:80/proxy/healthz
```

For the Argo CD UI (full install), run `kubectl -n argocd port-forward svc/argocd-server 8443:443` and open https://localhost:8443. Obtain the initial admin password locally from the Argo CD secret if needed; never put it in Git or show it on the exam recording.

### Monitor the actual Kubernetes application

Use this instead of the Compose monitoring stack for the full Git-to-dashboard chain. Stop any local Compose stack first to free ports 3000 and 9090. Monitoring runs in its own namespace and is not part of the Argo CD application. The Prometheus service account can only read Pods in the app namespace. Prometheus scrapes each ready app Pod independently for RED metrics and uses a stable Service target for availability. Both jobs scrape every 5 seconds. Grafana loads the same dashboard JSON from Git.

```bash
docker compose -f monitoring/compose.yaml down
bash monitoring/start-k8s.sh
kubectl -n monitoring get pods
```

Keep these three commands running in separate terminals:

```bash
kubectl -n monitoring port-forward svc/prometheus 9090:9090
kubectl -n monitoring port-forward svc/grafana 3000:3000
kubectl port-forward svc/mine 8080:80
```

Open http://localhost:9090/targets, http://localhost:3000/d/deployment-tracker-red and http://localhost:8080/metrics. Generate traffic in a fourth terminal (Ctrl+C to stop):

```bash
while true; do curl -fsS http://localhost:8080/healthz; sleep 1; done
```

The dashboard needs several scrapes before rates appear. Query `up{job="app"}` for Service availability and `up{job="app-pods"}` for individual ready Pods. When replicas are set to zero through Git, the stable Service target remains configured and its next failed scrape sets up to 0. Port forwarding to the app may need restarting after a Pod is replaced. Monitoring data is temporary (emptyDir), for local demonstrations only. The Grafana viewer is anonymous and should be accessed only through localhost port forwarding. If you change monitoring configuration, rerun the script and restart the monitoring Deployments to load it.

### Rehearse the eight live changes

Use your own local demo cluster and a clean Git working tree. Make one change at a time, commit and push, then revert the specific demo commit and push. Wait for Argo CD to sync before checking the result; to request a refresh use `kubectl -n argocd annotate application mine argocd.argoproj.io/refresh=normal --overwrite`. Do not change the frozen project after the deadline except as directed during the exam.

1. Readiness: change only readinessProbe.httpGet.path to /wrong. New Pods become unready; old ready Pods may remain during a rolling update. Check `kubectl get pods` and `kubectl describe pods -l app=mine`. Revert.
2. Scale: change replicas from 2 to 3 in Git. After sync, run `kubectl scale deployment mine --replicas=5`; self-heal restores 3. Revert the Git change to restore 2.
3. Rollback: use `git log -p -- k8s/deployment.yaml` to find the image-only deployment commit. Revert it, check the image and rollout, then revert that rollback to restore the current version.
4. ConfigMap: change PORT to 8081, containerPort to 8081 and prometheus.io/port to "8081" in the Pod template in one commit. The named http port keeps probes and Service aligned. Wait for rollout, check `kubectl exec deployment/mine -- printenv PORT` and call the Service health endpoint. Revert.
5. Service: `kubectl delete service mine`, then `kubectl get svc -w`. Argo CD self-heal recreates it from Git.
6. Failing test: add a test with `assert False` to tests/test_api.py. On an authorized temporary main push, the test job fails and publish is skipped because it needs test. Revert immediately after demonstrating. A PR alone does not publish even when green.
7. Stop app: change replicas to 0 through Git. Watch `up{job="app"}` in Prometheus; the next failed scrape (5s interval, up to 4s timeout) marks it down. Revert to restore the app. Prometheus and Grafana stay running.
8. Terraform: change host_port in infra/variables.tf, then run terraform plan from infra/. Plan shows proposed changes, not applied changes. Restore the original setting. To show a replacement rather than first creation, prepare baseline state before the exam. Avoid conflicts with the app port-forward (stop it or use an alternate host port).

### Known limitations

Deployment records are held in process memory; replicas do not share a database and restarting a Pod loses its records. The app reads PORT, but does not enforce API_KEY authentication or use FLASK_DEBUG in its code. The Secret reference is an infrastructure exercise, not an authentication feature. Terraform is a separate Docker deployment path, not the Kubernetes provisioner.
