# Architecture decisions

The larger decisions, with their reasons. Every setting that was chosen during the build is listed in [decisions.md](../../decisions.md).

- [1. Gateway API with Traefik for traffic](0001-gateway-api-with-traefik.md)
- [2. A canary result can be "not enough data"](0002-three-result-analysis.md)
- [3. Only a Git revert ends an aborted release](0003-git-revert-repairs-an-abort.md)
- [4. Keyless signatures in the cloud, a local key on a laptop](0004-signing-keyless-and-local-key.md)
- [5. No public load balancer in v1](0005-no-public-endpoint-in-v1.md)
- [6. Account-specific values enter at bootstrap](0006-account-id-stays-out-of-git.md)
- [7. The local platform has its own small Git server](0007-local-git-server.md)
- [8. Prod is a namespace on the dev cluster in v1](0008-prod-is-a-namespace.md)
