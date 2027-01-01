# 1. Gateway API with Traefik for traffic

Date: 2027-01-01. Status: accepted.

The release flow needs exact traffic shares (10%, 50%, 100%) on kind and on EKS. Without a traffic router, Argo Rollouts can only approximate them with the number of pods: 10% would need ten pods.

**Decision.** Use the Kubernetes Gateway API, with Traefik as the implementation and the Argo Rollouts Gateway API plugin. Traefik runs with its other providers switched off.

**Why not**
- *ingress-nginx:* the project was retired in 2026.
- *AWS load balancer weights:* they do not exist on kind, so the local version would test something else.
- *A service mesh:* out of scope, and heavy for one application.
- *Traefik's own resources:* they work, but tie the workloads to one product.

**Consequences.** The same `HTTPRoute` runs everywhere, and Traefik can be replaced. The plugin is one more part that must match the version of Argo Rollouts. It is copied from a pinned image, so a controller restart does not need GitHub. Argo CD must ignore the route weights, or self-heal would fight with a running canary.
