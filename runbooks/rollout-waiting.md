# A release waits for a decision

**What it means.** The analysis was inconclusive: fewer than 20 requests a minute reached the new version, or its success rate was between 95% and 99%. **Inconclusive does not mean healthy.**

1. See why:
   ```bash
   k -n NAMESPACE get analysisrun --sort-by=.metadata.creationTimestamp | tail -2
   ```
2. Too little traffic (the values are empty): create some, then continue. At 10% weight, the canary needs at least 4 requests per second in total.
   ```bash
   node scripts/load.mjs --duration 300 --apps api,web &
   k -n NAMESPACE patch rollout sample-api --subresource=status --type=merge -p '{"status":{"pauseConditions":null}}'
   ```
   The next analysis decides with real data. This patch changes only the progress of the release, not what is deployed.
3. Some errors, but not many: do not continue. Revert the commit, and find the errors in the logs.
