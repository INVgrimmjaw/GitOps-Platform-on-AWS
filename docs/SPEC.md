# GitOps Platform on AWS

A reproducible Kubernetes platform: Terraform creates the infrastructure, Argo CD deploys everything from Git, and bad releases are stopped automatically by canary analysis.

> **Status: build specification.** Claude Code: treat this file as the source of truth. Read "Working rules" first, then build one milestone at a time.

## Scope

**In scope**
- Complete local version on kind, so most of the work costs nothing
- AWS version on EKS, created and destroyed on demand
- GitOps delivery, canary releases, secrets, policy, observability, backup and restore
- A small sample app (React frontend, Node.js API) used to prove all of it

**Out of scope for v1:** multi-region, service mesh, multiple AWS accounts, a custom developer portal.

## Cost warning

The EKS control plane, NAT gateways, load balancers and nodes are billed for as long as they exist, even when idle. Milestones 1 to 5 run locally. From Milestone 6 onwards: set an AWS Budget alert first, estimate the cost before applying, and destroy the environment after each session.

## Stack

| Part | Choice |
|---|---|
| Sample frontend | React with Vite, TypeScript, served as static files by a non-root web server |
| Sample API | Node.js with Express 5, TypeScript, Zod, `pino-http`, `helmet` |
| Infrastructure | Terraform, S3 remote state with locking |
| Cluster | kind locally, Amazon EKS in the cloud |
| Delivery | Argo CD (app-of-apps), Argo Rollouts |
| Packaging | Helm for third-party software, Kustomize overlays for the sample app |
| CI | GitHub Actions with OIDC to AWS, no stored AWS keys |
| Secrets | External Secrets Operator with AWS Secrets Manager |
| Policy | Kyverno |
| Observability | Prometheus, Grafana, Loki, OpenTelemetry, Alertmanager |
| Backup | Velero |

## Architecture

```mermaid
flowchart LR
  D[Developer] --> R[App repository]
  R --> CI[GitHub Actions]
  CI -->|test, scan, sign, push| E[(ECR)]
  CI -->|pull request with new digest| G[GitOps configuration]
  G --> A[Argo CD]
  A --> K[Kubernetes]
  K --> RO[Argo Rollouts]
  PR[Prometheus] -->|error rate and latency| RO
  T[Terraform] --> AWS[VPC, EKS, IAM, ECR]
  AWS --> K
```

## Repository layout

```text
app/web/                React frontend, tests, Dockerfile
app/api/                Node.js API, tests, Dockerfile
infra/modules/          network, cluster, registry, identity
infra/envs/dev/         dev environment
platform/               Argo CD applications for shared components
workloads/base/         manifests for the frontend and API
workloads/overlays/     local, dev and prod
policies/               Kyverno policies and their tests
runbooks/               what to do for each alert
scripts/                local-up, local-down, cloud-down
docs/adr/               decisions
```

## Release flow

1. A pull request runs tests, linting, manifest validation and `terraform plan`.
2. A merge builds one image each for the frontend and API, scans them, creates SBOMs, signs them and pushes them.
3. CI opens a pull request that updates the image **digests** in the dev overlay.
4. Argo CD syncs the change. Argo Rollouts moves traffic 10%, then 50%, then 100%.
5. Each step checks success rate and p95 latency in Prometheus. A failed check aborts the rollout and returns traffic to the stable version.
6. Promotion to prod is a pull request with the same digests. Never rebuild for prod.

**Important:** an aborted rollout protects users, but Git still asks for the bad version. The runbook must include reverting the commit, and an alert must stay active until Git and the cluster agree. Also handle low traffic: too few requests means "inconclusive", not "healthy".

## Security

- Private nodes, and restricted access to the cluster API endpoint.
- Workloads get AWS access through EKS Pod Identity or IRSA, with one narrow role each.
- GitHub's AWS trust policy is limited to this repository and specific branches or environments.
- Policies reject images that are unsigned, use mutable tags, run as root or have no resource limits.
- Default-deny network policies in workload namespaces.
- No secret values in Git or in Terraform outputs. Remember Terraform state can contain secrets, so encrypt and restrict it.

## Reliability targets

- Sample API SLO: 99.9% success over 30 days, p95 under 200 ms, with burn-rate alerts
- A bad release is aborted in under 5 minutes with at most 10% of traffic exposed
- Empty AWS account to working platform with documented commands, with the time recorded
- Backup restored into a clean cluster, with the actual recovery time recorded

## Milestones

1. **Sample app:** a React page showing the running version and API status, plus a Node.js API with health checks, metrics, graceful shutdown and a fault-injection flag for tests. *Done when* tests and both image builds pass.
2. **Local platform:** kind and Argo CD from one script. *Done when* a Git change reaches the cluster without `kubectl apply`.
3. **Observability:** dashboards, SLO alerts, runbooks. *Done when* an injected fault fires the correct alert.
4. **Canary releases.** *Done when* a deliberately broken release is aborted automatically while load is running.
5. **Policy and supply chain:** scan, sign, verify. *Done when* an unsigned image is rejected.
6. **AWS:** Terraform for network, cluster, registry and identity. *Done when* I have reviewed the plan and cost estimate, applied it, and the same Git configuration runs on EKS.
7. **Secrets and backup.** *Done when* a rotated secret reaches the app and a restore works.
8. **Game day:** node loss, bad release, deleted namespace, failed dependency. *Done when* each has a short written incident report and `cloud-down` leaves no billable resources.

## GitHub README requirement

**Every push to GitHub must include a `README.md` that explains the architecture of the project as it is actually built.** This build specification is not that README.

- In Milestone 1, before the first commit, move this file to `docs/SPEC.md` and create a new `README.md`. From then on, `docs/SPEC.md` is the source of truth for the build.
- The new `README.md` must contain:
  1. What the project does and the problem it solves
  2. **Architecture:** a Mermaid diagram, what each component does, and how a request or job moves through the system
  3. Tech stack, with a short reason for each main choice
  4. Folder structure
  5. How to run it locally and how to run the tests
  6. Security decisions, trade-offs and known limitations
  7. Current status: which milestones are finished and which are planned
- Update `README.md` in the same commit as any change to components, data flow, setup or folder structure.
- Never describe planned features as if they already exist. Label them "Planned".
- Before each push, compare the README with the code and fix any mismatch. If it is missing or out of date, do not push.

## Working rules for Claude Code


3. Use current stable versions and check that Kubernetes, Argo and the add-ons are compatible. Read official docs instead of relying on memory.
4. **Never run `terraform apply` or `terraform destroy` yourself.** Produce the plan and cost estimate, then let me run it.
5. Before any `kubectl` or `helm` change, confirm which cluster the context points to.
6. After bootstrap, change the cluster through Git only.
7. Never commit secrets, state files, kubeconfigs or account IDs.
8. Record major decisions in `docs/adr/`.
9. Never invent benchmark numbers. Report only what was measured, along with the command used.
10. Follow the GitHub README requirement above on every push. In the last milestone, complete `README.md` with setup steps, screenshots, architecture, trade-offs, costs and measured results.


