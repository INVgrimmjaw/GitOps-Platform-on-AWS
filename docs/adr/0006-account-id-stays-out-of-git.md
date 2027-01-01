# 6. Account-specific values enter at bootstrap

Date: 2027-01-01. Status: accepted.

ECR addresses and bucket names contain the AWS account ID, which must not be in Git. Argo CD, however, deploys only what is in Git.

**Decision.** Git contains the image digest. The registry address, bucket names and region are parameters of the root Application, which the bootstrap script creates once from the Terraform outputs. Argo CD combines both with `sample-api=REGISTRY/gitops-platform/api@*`, where `@*` keeps the digest from Git.

**Consequences.** The same commit runs on kind and on EKS. The root Application is the one object that is not in Git. If it is lost, the bootstrap script creates it again.
