# The API answers too slowly

**What it means.** More than 5% of requests take longer than 200 ms.

1. Did a release cause it? Check as in [api-error-budget-burn](api-error-budget-burn.md), and revert if so.
2. Is the CPU limit reached? A throttled container is slow and not broken.
   ```bash
   k -n NAMESPACE get pods -l app.kubernetes.io/name=sample-api -o wide
   ```
   In Prometheus: `sum by (pod) (rate(container_cpu_cfs_throttled_periods_total{container="api"}[5m]))`
3. More traffic than usual? See "Requests by route and status" in Grafana. Raise `replicas` in the overlay, through Git.
4. All pods of one node are slow: look at the node (`k describe node NODE`), then drain it.
