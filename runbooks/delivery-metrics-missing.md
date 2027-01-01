# No metrics from Argo CD or Argo Rollouts

**What it means.** `RolloutAborted` and `ReleaseNotConverged` cannot fire. Releases still work, but nobody is told when one fails.

```bash
k -n argocd get pods
k -n argo-rollouts get pods
```

1. Pods restart: look for `OOMKilled` in `k describe pod`, and raise the memory limit in `platform/values`.
2. Pods are fine: check the targets in Prometheus (Status, Target health), and that the ServiceMonitors exist: `k get servicemonitors -A`.
3. Until it is repaired, check releases by hand: `scripts/status.sh`.
