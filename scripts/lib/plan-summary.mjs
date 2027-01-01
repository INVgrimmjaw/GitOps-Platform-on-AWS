// Reads "terraform show -json" and prints a short summary without any values: plans contain the
// account ID, and CI logs of a public repository are public.
import { readFileSync } from 'node:fs';

const plan = JSON.parse(readFileSync(0, 'utf8'));
// Everything that costs money for as long as it exists.
const billed = {
  aws_eks_cluster: 'EKS control plane, per hour',
  aws_eks_node_group: 'EC2 nodes, per hour',
  aws_nat_gateway: 'NAT gateway, per hour and per GB',
  aws_eip: 'public IPv4 address, per hour',
  aws_kms_key: 'KMS key, per month',
  aws_secretsmanager_secret: 'secret, per month',
};
const changes = (plan.resource_changes ?? []).filter((c) => c.mode === 'managed' && !c.change.actions.every((a) => a === 'no-op' || a === 'read'));
const counts = {};
const lines = [];
for (const { address, type, change } of changes) {
  const action = change.actions.includes('delete') && change.actions.includes('create') ? 'replace' : change.actions[0];
  counts[action] = (counts[action] ?? 0) + 1;
  const note = billed[type] && action !== 'delete' ? `  <- billed: ${billed[type]}` : '';
  if (note || action !== 'create') lines.push(`- ${action} ${address}${note}`);
}
console.log(`### Terraform plan\n\n${Object.entries(counts).map(([k, v]) => `${v} to ${k}`).join(', ') || 'No changes'}\n`);
if (lines.length) console.log(`${lines.join('\n')}\n`);
