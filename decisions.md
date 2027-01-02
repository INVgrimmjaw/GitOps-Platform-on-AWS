# Decisions

Settings chosen on 2027-01-01, when the whole specification was built in one go without questions. Each one can be changed. The larger ones have a longer explanation in [docs/adr](docs/adr/README.md).

## Needs your attention first

| Decision | Why it was chosen | If you disagree |
|---|---|---|
| All eight milestones were built at once, not one after the other with approval | You asked for it | Review in the order of the milestones in the [README](README.md#status) |
| Nothing was created in AWS, and `terraform apply` was not run | Rule 4 of the specification | Follow [docs/aws-setup.md](docs/aws-setup.md) |
| You are the only contributor | You asked for it. Commits have no co-author, the release workflow commits in the name of the person who started it, and Dependabot is off because its commits count as a contributor | Without Dependabot, updates are your job: compare `platform/apps/values.yaml`, `scripts/lib/versions.sh` and the lock files with new releases, for example once a month |
| The GitHub repository should stay public | Runners are free there, and required reviewers work only in public repositories on the Free plan. The AWS plan step needs them | GitHub Enterprise for a private repository |
| Budget alert at **25 USD** a month | Covers about 20 sessions of four hours | `budget_limit_usd` in `infra/bootstrap` |
| No receiver for alerts (Slack, email) | It needs an account and a secret of yours | Alertmanager settings in `platform/values/kube-prometheus-stack` |
| No public address on AWS | A public endpoint needs your domain and a certificate | [ADR 5](docs/adr/0005-no-public-endpoint-in-v1.md) |

## AWS and Terraform

| Setting | Value | Why |
|---|---|---|
| Region | `ap-south-1` (Mumbai) | An assumption about the closest region. `region` variable, and one line in `platform/secrets/dev/store.yaml` |
| Kubernetes | 1.37, standard support only | Supported by EKS, kind, Argo CD, Kyverno and External Secrets. Extended support would add 0.50 USD per hour |
| Nodes | 2 Spot nodes: t3a.large, t3.large or m6a.large, 30 GB encrypted disks | 8 GB of memory each fits the platform. Three types make it more likely that Spot has capacity |
| NAT | One gateway for both zones | Half the cost. An outage of one zone can cut off the other, which is acceptable for dev |
| Kubernetes API | Only the address ranges that you list, /24 or narrower. An empty list means private | No accidental `0.0.0.0/0` |
| State | S3 with encryption, versioning and S3 lock files | No DynamoDB table is needed any more |
| Access for pods | EKS Pod Identity, one role for each add-on | No stored keys, and simpler than IRSA |
| Access for GitHub | OIDC. Publish only from `main`, plan only from a protected environment | No stored keys. Pull requests cannot push images |
| Extra modules | `bootstrap` and `storage`, not in the specified layout | The state bucket and the budget must exist first. Logs and backups need buckets |
| Secret value | Entered by you after `apply`. Terraform creates only the empty container | The value never reaches Git or the state |
| Encryption of logs and backups | S3-managed key (the Terraform state has its own KMS key) | An own key costs 1 USD a month and widens two pod roles |
| ECR clean-up | Keeps the newest images. Untagged images are not expired | Signatures can look untagged, and deleting them would block deployments |

## Delivery

| Setting | Value | Why |
|---|---|---|
| Traffic | Gateway API with Traefik | ingress-nginx is retired. [ADR 1](docs/adr/0001-gateway-api-with-traefik.md) |
| Canary steps | 10%, 50%, 100% with analysis after the first two | As specified |
| Analysis | 4 measurements in one minute. Good: 99% success and p95 under 200 ms. Bad: under 95% success or p95 of 200 ms or more, twice | Fast enough to see in a demo, and one bad measurement alone does not abort |
| Too little traffic | Under 20 requests a minute: the release waits for a person | [ADR 2](docs/adr/0002-three-result-analysis.md) |
| Both apps are canaries | The web page too, not only the API | The same protection for both |
| Git after an abort | You revert. Nothing does it for you | [ADR 3](docs/adr/0003-git-revert-repairs-an-abort.md) |
| Argo CD sync | Automatic, with self-heal and prune, checks Git about every minute | Git is the only source. No webhook is needed |
| Failed syncs | Repeated without an end, always with the newest commit | With a limit, Argo CD gives up on a commit for good, also when only an outage was to blame |
| Workload namespaces | Created by Argo CD from the settings in `platform/apps`, not from a file in `workloads` | A drill showed that a deleted namespace did not come back otherwise. The price: a changed label on the namespace is repaired only at the next sync |
| Argo CD parts removed | Dex, notifications, ApplicationSet controller | Not used. Saves memory |
| Prod | A namespace on the dev cluster, promoted by pull request | One set of infrastructure. [ADR 8](docs/adr/0008-prod-is-a-namespace.md) |
| Not in v1 | Autoscaling, trace storage (traces become metrics only) | Memory and cost. Labelled as planned in the README |

## Security

| Setting | Value | Why |
|---|---|---|
| Policies | Digest, signature, non-root and resource limits are enforced. If Kyverno is down, no new pod starts | A check that can be skipped is not a check |
| Exceptions | The platform's own namespaces are listed one by one | They must start before Kyverno does. Their images are pinned instead |
| Signing in CI | Keyless, tied to `release.yaml` on `main` | No key to steal. [ADR 4](docs/adr/0004-signing-keyless-and-local-key.md) |
| Signing on your computer | A key pair in `.local`, which Git ignores. Nothing is sent to a public log | Works offline, and nothing about you is published |
| Network | Everything is blocked in the workload namespaces, except listed paths | A hijacked pod cannot reach the rest |
| Fault injection | Off by default. The API refuses it in prod | The drills need it, users do not |
| Image scan | Critical and high findings that have a fix stop the release | Findings without a fix cannot be acted on |

## Local platform

| Setting | Value | Why |
|---|---|---|
| Git and registry | Two small containers next to the cluster | No GitHub and no push for experiments. [ADR 7](docs/adr/0007-local-git-server.md) |
| kubeconfig | `.local/kubeconfig`, never `~/.kube/config` | The scripts cannot hit another cluster by mistake |
| Profiles | `lite` when Docker has less than 6 GB, otherwise `full` | This computer gives Docker 2.8 GB |
| Registry name | `registry.localhost:5000` | Kyverno 1.20 can read cosign 3 signatures from a registry without HTTPS only if its name ends in `.localhost` |
| Backup storage | VersityGW, a small S3 server, with `--with-backup` | MinIO no longer publishes community images |
| Ports | 8088 (apps), 5011 (registry), on 127.0.0.1 only | Less likely to be in use |

## Versions

Looked up on 2027-01-01 and pinned: images by digest, GitHub Actions by commit, charts by version.

| Choice | Instead of | Why |
|---|---|---|
| TypeScript 6.0 | 7 | `typescript-eslint` does not support 7 yet |
| `@prometheus-io/client` | `prom-client` | `prom-client` is deprecated |
| Node.js 26 | 24 | The current long-term version |
| Distroless images | Alpine | No shell or package manager in the running container |
| Caddy for the web page | nginx | Has request metrics built in, which the canary needs |
| OpenTelemetry collector, `contrib` edition | `k8s` edition | Only `contrib` can hand its metrics to Prometheus |
| Kyverno CEL policies | `ClusterPolicy` | Kyverno 1.20 refuses to create the old type |

All platform versions are in `platform/apps/values.yaml`, tools in `scripts/lib/versions.sh`.

## Live test

| Setting | Value | Why |
|---|---|---|
| Where | A GitHub runner, with the workflow `live-test` | This computer has too little free memory for the cluster. Runners are free for public repositories |
| When | Started by hand, not for each change | It takes about half an hour |
| Measured times | Only from the reports of this workflow | Rule 9 of the specification: no invented numbers |

## Repositories

- GitHub is the main repository: the workflows run there, and the signature policy trusts its `release.yaml`. Bitbucket holds a copy.
- After a move to another repository, run `bash scripts/configure-repo.sh OWNER/REPO` and commit the result.
- Before each push, `git status --short --ignored` must list `.local/` and every `*.tfvars` as ignored.
