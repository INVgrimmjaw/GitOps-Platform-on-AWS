# GitOps Platform on AWS

A Kubernetes platform where Git is the only way to deploy, and where a bad release stops itself. New versions get 10% of the traffic first. If requests fail or become slow, traffic returns to the old version without anyone being called.

The same configuration is made for a free cluster on your computer (kind) and for Amazon EKS.

> **Status:** the whole platform runs on a local cluster (kind), and all nine failure drills pass there. The AWS part is written and tested without an account, but **nobody has applied it yet**. See [Status](#status).

## The problem

Manual deployments leave no record, drift away from what was reviewed, and reach every user at once. This project answers three questions with code:

- **What is running?** Exactly what Git says, by image digest. Argo CD repairs manual changes.
- **Is the new version good?** Measurements decide, not hope. Too little traffic counts as "unknown", never as "healthy".
- **Who built this image?** Only images signed by this repository's own workflow may start.

![Grafana dashboard during a bad release: about half of the requests to the new pods fail, the old version keeps answering](docs/images/bad-release-dashboard.png)

*The drill `bad-release`. Top right: the new pods fail about half of their requests and are gone after a minute. Top left: the old version keeps answering.*

## Architecture

```mermaid
flowchart LR
  dev[Developer] -->|merge| git[(Git repository)]
  git --> ci[GitHub Actions]
  ci -->|build, test, scan, sign| reg[(Image registry)]
  ci -->|pull request with the new digest| git
  subgraph cluster[Kubernetes: kind or EKS]
    argo[Argo CD] -->|applies| ro[Argo Rollouts]
    ro -->|sets traffic weights| gw[Traefik gateway]
    gw --> stable[Stable pods]
    gw --> canary[Canary pods]
    stable -->|metrics| prom[Prometheus]
    canary -->|metrics| prom
    prom -->|success rate, p95| ro
    kyv[Kyverno] -->|checks every new pod| ro
    eso[External Secrets] -->|mounted file| stable
  end
  git -->|checked about every minute| argo
  reg -->|pulled by digest| cluster
  users[Users] --> gw
  sm[(AWS Secrets Manager)] --> eso
  tf[Terraform] -->|creates| cluster
```

| Component | What it does |
|---|---|
| [Sample API](app/api) | Express service with health checks, metrics, clean shutdown, and switchable faults for drills |
| [Sample web page](app/web) | Shows which version answers. Static files, served by Caddy |
| Argo CD | Compares the cluster with Git and applies the difference. One root application installs [everything else](platform/apps/values.yaml) in order |
| Argo Rollouts | Replaces a version step by step and asks Prometheus between the steps |
| Traefik | Entry point. Splits traffic by exact weights through the Gateway API |
| Prometheus, Grafana, Loki, OpenTelemetry | Metrics, dashboards, logs, and traces as metrics. [Alerts](platform/monitoring/rules) follow the error budget |
| Kyverno | Rejects pods without a digest, signature, resource limits or a non-root user |
| External Secrets | Copies secrets from AWS Secrets Manager (locally: from another namespace) |
| Velero | Nightly backup of the workload namespaces |
| [Terraform](infra) | Network, EKS, registry, storage, and one narrow AWS role for each job |

### How a release moves

1. A pull request runs the tests, the manifest checks and `terraform plan`.
2. After the merge, CI builds both images, scans them, lists their contents (SBOM), signs them and pushes them.
3. CI opens a pull request that writes the new digests into the dev overlay.
4. Argo CD applies the merged change. The new version gets 10% of the traffic, then 50%, then 100%.
5. After 10% and 50%, Prometheus is asked four times within a minute:

| Result | When | What happens |
|---|---|---|
| Good | at least 99% success and p95 under 200 ms | next step |
| Bad | twice under 95% success, or twice a p95 of 200 ms or more | all traffic returns to the old version |
| Unknown | fewer than 20 requests a minute, or between good and bad | the release waits for a person |

6. After an abort, Git still asks for the bad version. The alert `ReleaseNotConverged` stays on until someone reverts the commit ([runbook](runbooks/release-not-converged.md)).
7. Promotion to prod is a pull request with the same digests. Nothing is rebuilt.

**A request** enters Traefik. `/api` goes to the API, everything else to the web page. Each of them has its own canary.

## Tech stack

| Choice | Reason |
|---|---|
| Kubernetes 1.37 on kind and EKS | One configuration, two places. Most work costs nothing |
| Terraform with S3 locking | Testable without an AWS account, and no extra lock table |
| Argo CD and Argo Rollouts | Git as the only source, and measured releases |
| Gateway API with Traefik | Exact percentages everywhere. ingress-nginx is retired |
| Kyverno and cosign | Policies and signatures without a key in CI |
| External Secrets with EKS Pod Identity | No secret values in Git, no AWS keys in the cluster |
| Express 5, Zod, React, Vite, TypeScript | Small and typed. The app only exists to prove the platform |

Versions: [platform](platform/apps/values.yaml), [tools](scripts/lib/versions.sh). Larger choices: [docs/adr](docs/adr/README.md). All settings: [decisions.md](decisions.md).

## Folder structure

```text
app/api, app/web        sample application, tests, Dockerfiles
infra/bootstrap         budget alert and the bucket for Terraform state
infra/modules           network, cluster, registry, storage, identity
infra/envs/dev          the dev environment
platform/apps           the list of everything that Argo CD installs
platform/values         settings for each add-on: base, local, dev
platform/monitoring     alerts, dashboards and their tests
workloads               the sample app: base, and overlays for local, dev, prod
policies                what may run, with tests
scripts                 start, release, check, drills, clean up
.github/workflows       ci, release, promote, live-test
runbooks                what to do for each alert
docs                    specification, decisions, AWS setup, costs, incidents, pictures
```

## Run it locally

You need Docker with at least 4 GB of memory (6 GB for logs, traces and Grafana), kind, kubectl 1.36 or newer, Node.js 24 or newer, and Git. On Windows, run the scripts in Git Bash, or use `./scripts/run.ps1 local-up` in PowerShell.

```bash
bash scripts/local-up.sh                    # cluster, registry, Git server, Argo CD, platform, app
bash scripts/status.sh                      # what is synced and healthy
bash scripts/local-down.sh                  # remove everything again
```

Release a new version while there is traffic. Without traffic, the release waits for you, because nothing can be measured:

```bash
node scripts/load.mjs --duration 900 --apps api,web &     # ten requests a second for each app
bash scripts/local-release.sh 1.1.0                        # build, sign, and hand over to Git
```

The app is at http://sample.localhost:8088. The scripts use their own kubeconfig in `.local/`, so they cannot touch another cluster.

Practise failures, with measured times in `.local/reports/`:

```bash
bash scripts/drill.sh                       # list of the nine drills
bash scripts/drill.sh bad-release
```

## Run the tests

```bash
cd app/api && npm ci && npm run lint && npm run typecheck && npm test
cd app/web && npm ci && npm run lint && npm run typecheck && npm test
bash scripts/validate.sh                    # everything else, needs only Docker, kubectl and Node.js
bash scripts/validate.sh alerts policies    # or only some of the checks
```

On GitHub, [ci](.github/workflows/ci.yaml) runs all of this for each pull request and each push to `main`. [live-test](.github/workflows/live-test.yaml), started by hand, creates the whole local platform on a runner, carries out every drill and takes the pictures. It needs about half an hour.

`validate.sh` lints scripts and workflows, renders every chart, compares all manifests with their schemas, tests policies, alerts and canary queries, tests the Terraform code with fake credentials, and looks for insecure settings and secrets.

## AWS

Setup steps: [docs/aws-setup.md](docs/aws-setup.md). Estimated cost: **about 0.27 USD per hour**, 1.10 USD for four hours, 199 USD if it is left running for a month ([calculation](docs/cost-estimate.md)). Run `scripts/cloud-down.sh` after each session.

## Security

- **No stored AWS keys.** GitHub logs in with OIDC. Only `main` can publish images, and only a protected environment can run a plan. Each pod role has one job.
- **Only known images.** Digest and signature are checked before a pod starts. If Kyverno is down, new workload pods do not start.
- **Closed by default.** Network policies block everything that is not listed. Nodes are private, and the EKS API accepts only the addresses that you list.
- **Nothing private in Git.** Secret values are entered by hand and never pass through Terraform. The AWS account ID is passed once at start-up.

## Trade-offs and known limitations

- **Prod is a namespace on the dev cluster.** The promotion is real, the isolation is not ([ADR 8](docs/adr/0008-prod-is-a-namespace.md)).
- **No public address on AWS** until there is a domain and a certificate. Access is through port forwarding.
- **Git is not reverted automatically** after an abort ([ADR 3](docs/adr/0003-git-revert-repairs-an-abort.md)).
- **One NAT gateway and Spot nodes.** Cheap, but not made for high availability.
- **Cloud signatures need Sigstore.** If it cannot be reached, new pods wait.
- **Metrics are kept for 7 days** on AWS. The 30-day target is watched through burn rates.
- Old assets of the web page can be missing for a moment during a canary. The browser then needs a reload.

Planned: alert receiver, public endpoint with TLS, separate prod cluster, autoscaling, trace storage.

## Status

Last checked on 2027-01-02.

| Milestone | State | Missing |
|---|---|---|
| 1. Sample app | **Finished** | |
| 2. Local platform | **Finished** | |
| 3. Observability | **Finished** | |
| 4. Canary releases | **Finished** | |
| 5. Policy and supply chain | Works on the local cluster | First run of `release` and `promote`. They need the AWS registry |
| 6. AWS | Code complete, tested with fake credentials | Real plan, review, apply |
| 7. Secrets and backup | Works on the local cluster | The same on AWS |
| 8. Game day | Done on the local cluster, with [incident reports](docs/incidents/README.md) | The same on EKS, and a check that `cloud-down` leaves nothing behind |

![Argo CD lists the parts of the platform, all healthy and synced](docs/images/argo-cd.png)

### Measured on a live cluster

All values come from [one run of live-test](https://github.com/INVgrimmjaw/GitOps-Platform-on-AWS/actions/runs/53247909634) on a GitHub runner with kind. It is one run on one node, not a benchmark. Each drill is `scripts/drill.sh NAME`.

| Drill | What happened | Time |
|---|---|---|
| (start) | `scripts/local-up.sh --profile full --with-backup`, from nothing to everything healthy | 7 min 13 s |
| `bad-release` | A version that fails half of its requests was aborted, with at most 10% of the traffic. 153 of 8400 requests failed | 51 s |
| `quiet-release` | Without traffic, the release waited at 10% for a person | |
| `metrics-down` | Without Prometheus, the release was aborted and not promoted | 63 s |
| `unsigned-image` | The signed image was accepted, the unsigned one rejected | |
| `fault-alert` | 30% injected errors raised the error alert, and not the one for latency | 101 s |
| `rotate-secret` | A new secret value reached the app in the same pods | 84 s |
| `deleted-namespace` | Argo CD rebuilt the whole namespace from Git | 84 s |
| `restore` | Velero brought the namespace back, with an object that is not in Git | 39 s |
| `node-loss` | The only node restarted, and everything recovered | 93 s |

A change in Git started a rollout after 35 to 127 seconds (eight measurements in five runs).

### Reliability targets

| Target | Measured |
|---|---|
| API: 99.9% success over 30 days, p95 under 200 ms | Not measured. It needs 30 days of operation |
| Bad release aborted in under 5 minutes, with at most 10% of the traffic | **Met** on kind: 51 s, 10% |
| Empty AWS account to working platform | Not measured yet |
| Restore into a clean cluster | Not measured yet. Restoring a deleted namespace in the same cluster took 39 s |

### Check results

| Check | Command | Result |
|---|---|---|
| API tests | `npm test` in `app/api` | 18 of 18, 96.69% of statements covered |
| Web tests | `npm test` in `app/web` | 4 of 4 |
| Images, restricted like in the cluster | `scripts/image-smoke-test.sh` | both pass |
| Policies | `scripts/validate.sh policies` | 14 of 14 |
| Alerts and canary queries | `scripts/validate.sh alerts` | 21 rules, all tests pass |
| Charts and manifests | `scripts/validate.sh manifests` | 8 charts in 2 environments, all resources match their schemas |
| Scripts and workflows | `scripts/validate.sh scripts workflows` | pass |
| Terraform | `scripts/validate.sh terraform` | all 7 configurations pass, with fake credentials |
| Insecure settings and secrets | `scripts/validate.sh security` | pass |
