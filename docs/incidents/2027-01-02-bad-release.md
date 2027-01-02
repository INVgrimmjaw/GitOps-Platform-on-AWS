# 2027-01-02: a release that fails half of its requests

- **Environment:** local platform on kind, one node, [run of live-test](https://github.com/INVgrimmjaw/GitOps-Platform-on-AWS/actions/runs/53247909634)
- **Command:** `scripts/drill.sh bad-release`
- **Impact:** 153 of 8400 requests failed (success rate 98.18% during seven minutes at 20 requests per second)

| Time | What happened |
|---|---|
| 0 s | The bad version is committed to Git |
| 35 s | The rollout starts. 10% of the traffic goes to the new pods |
| 86 s | The analysis fails. All traffic returns to the old version, 51 s after the rollout started |
| 280 s | `ReleaseNotConverged` fires, because Git still asks for the bad version. The commit is reverted |
| 304 s | Git and the cluster agree again |

**Worked:** nobody had to act to protect the users. **Did not work:** nothing. **Changes:** none.
