# 4. Keyless signatures in the cloud, a local key on a laptop

Date: 2027-01-01. Status: accepted.

**Decision.** The release workflow signs with its GitHub identity (Sigstore keyless). The cluster trusts exactly one workflow file on one branch. Locally there is no such identity, so `local-release.sh` creates a key pair for this computer. Local signatures are not sent to the public transparency log.

The public key of the local cluster is stored in a ConfigMap by the bootstrap script, not in Git, because it is different on each computer.

**Consequences.** There is no signing key in CI that could be stolen. Renaming `release.yaml` or the branch breaks the trust, and the policy must change first. Cloud verification needs to reach Sigstore. Policies fail closed, so an outage there stops new pods, but not running ones. Kyverno 1.20 no longer accepts the older `ClusterPolicy` type, so all policies use the CEL types (`ValidatingPolicy`, `ImageValidatingPolicy`).
