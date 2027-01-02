# Incident reports

Written after drills that were really carried out, with the times from their reports. All of them ran on a local cluster. The game day on EKS is **planned**.

| Situation | Result | Report |
|---|---|---|
| Bad release | Aborted after 51 s | [2027-01-02](2027-01-02-bad-release.md) |
| Deleted namespace | Failed at first, fixed, then rebuilt in 84 s | [2027-01-01](2027-01-01-deleted-namespace.md) |
| Failed dependency (Prometheus) | Release aborted, not promoted | [2027-01-02](2027-01-02-metrics-down.md) |
| Node loss | Recovered in 93 s | [2027-01-02](2027-01-02-node-loss.md) |

Each drill writes its times to `.local/reports/`. Copy the facts into a new file here, named `YYYY-MM-DD-short-name.md`.

## Template

```markdown
# DATE: what happened, in one line

- Environment and commit:
- Command:
- Impact: who noticed what, and for how long (measured)
- Timeline: times from the drill report
- What worked:
- What did not work:
- Changes: with links to commits
```
