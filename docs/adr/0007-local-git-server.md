# 7. The local platform has its own small Git server

Date: 2027-01-01. Status: accepted.

Argo CD needs a Git address. With GitHub, each local experiment would need a push, internet access and a public or stored credential.

**Decision.** `local-up.sh` starts a small read-only Git server next to the cluster. `local-sync.sh` copies `platform/`, `workloads/` and `policies/` from the working tree into it as a commit. Your own repository is never changed.

**Consequences.** It works offline, and broken releases for drills never reach the real history. Digests of local images exist only there. Changes enter through `docker exec`, so no pod can change what Argo CD deploys.
