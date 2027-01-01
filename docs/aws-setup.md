# AWS setup

**Status: written without an AWS account. Nobody has applied it yet.** Run `bash scripts/validate.sh terraform` first: on the day this was written, only two of the seven Terraform configurations had been tested (see the [README](../README.md#status)). Expect to fix small things on the first real run.

You run every step that creates or deletes something. Read [the cost estimate](cost-estimate.md) first: about 0.27 USD per hour.

## Before you start

- AWS CLI v2, Terraform 1.17, kubectl 1.36 or newer, Node.js 24 or newer
- Short-lived AWS credentials, for example `aws configure sso`. Do not create access keys for this.
- A GitHub repository that contains this project

## 1. Budget alert and state bucket

```bash
cd infra/bootstrap
cp terraform.tfvars.example terraform.tfvars      # your email address
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

The state of this step stays on your computer, because it creates the bucket that all other states use. Keep the file `terraform.tfstate`. Git ignores it.

## 2. Values for the environment

```bash
terraform -chdir=infra/bootstrap output -raw backend_config > infra/envs/dev/backend.hcl
cp infra/envs/dev/terraform.tfvars.example infra/envs/dev/terraform.tfvars
```

Fill in `terraform.tfvars`. The comments show how to find each value. **The GitHub IDs matter:** repositories created after 15 July 2026 use them in their identity, and AWS refuses the login without them.

## 3. Trust your repository

The signature policy already trusts `INVgrimmjaw/GitOps-Platform-on-AWS`. For another repository:

```bash
bash scripts/configure-repo.sh OWNER/REPO
git commit -am "Trust the release workflow of this repository" && git push
```

## 4. Plan, read, apply

```bash
bash scripts/cloud-plan.sh
terraform -chdir=infra/envs/dev show tfplan
terraform -chdir=infra/envs/dev apply tfplan      # costs start here
```

Write down the start time. It is part of the reliability targets.

## 5. Secret value and images

- Set the secret: [rotate-secret](../runbooks/rotate-secret.md)
- In GitHub, create the environment `aws-plan` with yourself as a required reviewer. Then add:

| Kind | Name | Value |
|---|---|---|
| Secret | `AWS_PUBLISH_ROLE_ARN`, `AWS_PLAN_ROLE_ARN` | `terraform -chdir=infra/envs/dev output github_role_arns` |
| Secret | `TF_BACKEND_HCL`, `TF_VARS` | the contents of the two files from step 2 |
| Variable | `AWS_REGION` | `ap-south-1` |
| Variable | `AWS_RELEASE_CONFIGURED`, `AWS_PLAN_ROLE_CONFIGURED` | `true` |

- Allow GitHub Actions to create pull requests (Settings, Actions, General).
- Change something in `app/`, or run the release workflow again. It opens a pull request with the first digests. Merge it. Until then, the overlays contain a digest of zeros, and no pod can start.

## 6. Argo CD

```bash
bash scripts/cloud-bootstrap.sh https://github.com/OWNER/REPO.git
bash scripts/cloud-open.sh app
```

The first version goes live without a canary, because there is nothing to compare it with. Every later release needs traffic, or it waits for a person. With `cloud-open.sh app` running in another terminal:

```bash
node scripts/load.mjs --duration 900 --host sample-dev.localhost --port 8090 --apps api,web
```

A private repository also needs a read-only deploy key in Argo CD: see [its documentation](https://argo-cd.readthedocs.io/en/stable/operator-manual/declarative-setup/#repositories).

## 7. After every session

```bash
bash scripts/cloud-down.sh
```

It deletes the applications and volumes, runs `terraform destroy`, and then searches for anything that still costs money.
