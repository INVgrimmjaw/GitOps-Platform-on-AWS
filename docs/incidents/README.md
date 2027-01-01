# Incident reports

**Planned.** No game day has been run yet, so there are no reports. Results are added only after a drill was really carried out.

Each drill prints its result and writes the measured times to `.local/reports/`. Copy the facts into a new file here, named `YYYY-MM-DD-short-name.md`.

| Situation | Drill | Report |
|---|---|---|
| Bad release | `scripts/drill.sh bad-release` | not run yet |
| Deleted namespace | `scripts/drill.sh deleted-namespace` | not run yet |
| Failed dependency (Prometheus) | `scripts/drill.sh metrics-down` | not run yet |
| Node loss | `scripts/drill.sh node-loss`, and on EKS: terminate one instance | not run yet |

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
