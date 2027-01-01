# The API fails too many requests

**What it means.** At this rate, the 30-day error budget (0.1% of requests) runs out early: in about 2 days (fast) or 5 days (medium). The slow alert means the budget will just not last.

**First question: did a release cause it?**

```bash
k -n NAMESPACE get rollout sample-api
git log --oneline -5 -- workloads/
```

- A rollout is running or has just finished: revert the last deployment commit. Do not search for the cause first.
- No recent release: continue below.

**Find the cause**

1. Grafana, dashboard "Sample API: objectives": is it one pod, one route, or everything?
2. Read the errors:
   ```bash
   k -n NAMESPACE logs -l app.kubernetes.io/name=sample-api --since=10m | grep '"level":"error"' | tail -20
   ```
3. `"error":"injected_fault"` in the answers means that a test is running. Find out who runs it, and stop it.
4. One bad pod: delete it. The rollout creates a new one.
   ```bash
   k -n NAMESPACE delete pod POD
   ```

**It is over when** the alert stops. The short window clears within about 5 minutes after the last errors.
