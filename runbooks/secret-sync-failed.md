# A secret cannot be read from the store

**What it means.** External Secrets cannot refresh a secret. Pods keep the last value, so nothing breaks at once. It breaks when the old value is revoked. **Do not revoke an old key while this alert is active.**

```bash
k get externalsecrets -A
k -n NAMESPACE describe externalsecret sample-api | tail -15
k describe clustersecretstore platform-secrets | tail -15
```

| Message | Do |
|---|---|
| `AccessDenied` | The name is outside `gitops-platform/dev/`, or the Pod Identity association is missing. Check `infra/modules/identity` |
| `ResourceNotFound` | The secret has no value yet: [rotate-secret](rotate-secret.md) |
| `property ... does not exist` | The value must be JSON with the keys `api-key` and `revision` |
| The store is not ready | Check the pods in `external-secrets` and their access to the internet |
