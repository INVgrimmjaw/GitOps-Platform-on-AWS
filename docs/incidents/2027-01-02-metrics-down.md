# 2027-01-02: a release while Prometheus is down

- **Environment:** local platform on kind, one node, [run of live-test](https://github.com/INVgrimmjaw/GitOps-Platform-on-AWS/actions/runs/53247909634)
- **Command:** `scripts/drill.sh metrics-down`
- **Impact:** none for users. The release did not happen

| Time | What happened |
|---|---|
| 62 s | A harmless release starts. From now on, Prometheus is stopped again and again |
| 125 s | The analysis gives up after repeated errors. All traffic returns to the old version |

**Worked:** a release that cannot be measured is not promoted. **Did not work:** nothing. **Changes:** none. Repeat the release when Prometheus is back.
