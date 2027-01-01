# A release was stopped automatically

**What it means.** The canary failed its analysis, or did not start. Traffic is back on the stable version, so users are protected.

**Git still asks for the bad version.** Nothing tries it again by itself, but the next change to this overlay would. The state is only repaired when Git is.

1. **Revert the deployment commit now.** Understand it later.
   ```bash
   git log --oneline -3 -- workloads/overlays/dev
   git revert COMMIT          # then open and merge the pull request
   ```
   Local platform: undo the change in `workloads/overlays/local` and run `scripts/local-sync.sh`.
2. Wait until the rollout is `Healthy`. Argo Rollouts sees that the wanted version is the stable one and finishes without a new canary.
   ```bash
   k -n NAMESPACE get rollout sample-api -w
   ```
3. Find the reason:
   ```bash
   k -n NAMESPACE get analysisrun --sort-by=.metadata.creationTimestamp | tail -3
   k -n NAMESPACE get analysisrun NAME -o jsonpath='{range .status.metricResults[*]}{.name}{" "}{.phase}{" "}{.measurements[*].value}{"\n"}{end}'
   ```
   - `Failed`: the numbers were bad. Read the logs of the canary pods in Loki.
   - `Error`: Prometheus could not be asked. The release may be fine: repair Prometheus, then deploy again.
   - No analysis run: the pods did not start. Look for `FailedCreate` or `ImagePullBackOff` events.

**Do not** use `kubectl argo rollouts undo` or `promote --full`. The first is a change that Argo CD reverts, and the second sends all traffic to the version that just failed.

`ReleaseNotConverged` stays active until the revert has arrived. That is intended.
