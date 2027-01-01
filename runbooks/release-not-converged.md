# Git and the cluster do not agree

**What it means.** For more than 3 minutes, an application is out of sync or not healthy. The alert ends only when both are fine again.

```bash
k -n argocd get applications
k -n argocd get application NAME -o jsonpath='{.status.conditions}{"\n"}{.status.operationState.message}{"\n"}'
```

| You see | Meaning | Do |
|---|---|---|
| `Synced`, `Degraded`, and a rollout is aborted | Git asks for a version that failed | [rollout-aborted](rollout-aborted.md): revert the commit |
| `OutOfSync` with a sync error | The manifests were rejected, often by a policy or a schema | Fix the manifest in Git |
| `OutOfSync` again and again | Two controllers change the same field | Compare with `k -n argocd get application NAME -o yaml`, then add an `ignoreDifferences` rule in `platform/apps` |
| `Unknown` | Argo CD cannot read Git | Check the repository address and the logs of `argocd-repo-server` |
| `Missing` | Something was deleted | Self-heal brings it back. If not, read the sync error |
