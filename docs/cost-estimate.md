# Cost estimate for the dev environment

Calculated on 2027-01-01 for **ap-south-1 (Mumbai)** from the public AWS price list (published 2026-12-10 to 2026-12-15). US dollars, without tax, free tier or discounts. This is an estimate, not a bill: nothing has been created yet.

| Resource | Amount | Price | Per hour |
|---|---|---|---|
| EKS control plane (standard support) | 1 | 0.10 per hour | 0.1000 |
| Nodes, t3a.large, **on-demand price** | 2 | 0.0493 per hour | 0.0986 |
| NAT gateway | 1 | 0.056 per hour | 0.0560 |
| Public IPv4 address (NAT) | 1 | 0.005 per hour | 0.0050 |
| gp3 volumes: 2 x 30 GB nodes, 25 GB data | 85 GB | 0.0912 per GB-month | 0.0106 |
| KMS key for Kubernetes secrets | 1 | 1.00 per month | 0.0014 |
| Secrets Manager | 1 | 0.40 per month | 0.0005 |
| **Total** | | | **0.27** |

| Use | Cost |
|---|---|
| One session of 4 hours | about **1.10** |
| Ten sessions a month | about 11 |
| Left running for a month (730 hours) | about **199** |

**Not included, because they depend on use:** data through the NAT gateway (0.056 per GB), ECR storage (0.10 per GB-month), S3, CloudWatch logs of the control plane, and data transfer.

**What keeps it low**
- Nodes use Spot by default, which costs less than the on-demand price in the table. Spot prices change all the time, so none is quoted here.
- One NAT gateway instead of two, and a free S3 endpoint, so that image layers and backups do not pass through NAT.
- No load balancer ([ADR 5](adr/0005-no-public-endpoint-in-v1.md)).
- `upgrade_policy = STANDARD`: a cluster on an old version would otherwise move to extended support, which adds 0.50 per hour.

**What stays after `cloud-down`:** the state bucket and its KMS key, about 1 USD a month, and the free budget alert.

The budget alert is set to 25 USD a month by default. It warns at 50%, 80% and 100%, and when the forecast passes 100%. AWS updates billing data only a few times a day, so the alert is a safety net and not a switch: run `cloud-down` after each session.

## Check the prices again

```bash
curl -s https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEKS/current/ap-south-1/index.json | grep -A12 'cluster usage in'
```
