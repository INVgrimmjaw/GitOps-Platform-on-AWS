# No metrics from the API

**What it means.** Prometheus reaches no API pod. The other API alerts cannot fire, and a canary analysis ends as an error. Treat the API as down until you know better.

1. Does the API work for users? Open the application. If not, continue with the pods:
   ```bash
   k get pods -A -l app.kubernetes.io/name=sample-api
   k -n NAMESPACE describe rollout sample-api | tail -20
   ```
2. Pods run, but there are no metrics: open Prometheus, Status, Target health.
   - Target missing: the `PodMonitor` or its labels changed.
   - Target down with a timeout: the `allow-metrics` network policy does not match. It expects pods labelled `app.kubernetes.io/name: prometheus` in the namespace `monitoring`.
3. No pod exists: events of the ReplicaSet show if an admission policy rejected it.
   ```bash
   k -n NAMESPACE get events --field-selector reason=FailedCreate
   ```
