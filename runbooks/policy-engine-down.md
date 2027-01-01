# The policy engine is down

**What it means.** Kyverno does not answer. The policies fail closed, so **no new workload pod can start**: no release, no rescheduling, no scaling. Running pods are not affected. Platform namespaces are excluded, so the platform can repair itself.

1. `k -n kyverno get pods` and `k -n kyverno logs deploy/kyverno-admission-controller --tail=50`
2. `OOMKilled`: raise the limit in `platform/values/kyverno`, through Git.
3. Signature checks time out: Kyverno cannot reach the registry or Sigstore. Check the egress, and on AWS the Pod Identity role of Kyverno.

**Last resort, only if users are affected and the repair takes long:** set `failurePolicy: Ignore` in `policies/`, through Git with a review. Unsigned images are then possible. Write down when it was changed, and revert it on the same day.
