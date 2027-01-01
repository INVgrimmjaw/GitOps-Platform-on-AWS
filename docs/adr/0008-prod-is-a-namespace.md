# 8. Prod is a namespace on the dev cluster in v1

Date: 2027-01-01. Status: accepted.

The specification asks for a prod overlay and a promotion by pull request. It excludes several AWS accounts, and only one environment has infrastructure.

**Decision.** The namespace `sample-prod` runs on the same EKS cluster as `sample-dev`. It has its own overlay, its own digests, three replicas, and fault injection that the application itself refuses in prod.

**Consequences.** The promotion flow is real and costs nothing extra. The isolation is not that of a real production: a cluster problem hits both. A separate cluster needs a new directory in `infra/envs` and a second bootstrap, and no change to the workloads.
