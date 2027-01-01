# There is no good backup

```bash
k -n velero get backups.velero.io --sort-by=.metadata.creationTimestamp | tail -5
k -n velero get backupstoragelocations
k -n velero logs deploy/velero --since=24h | grep -i error | tail -20
```

1. Location `Unavailable`: on AWS, check the bucket and the Pod Identity role of Velero.
2. `PartiallyFailed`: some objects could not be saved. The log names them.
3. Repair the cause, then create a backup now and wait for `Completed`. This adds an object and does not change the platform:
   ```bash
   k -n velero create -f - <<'YAML'
   apiVersion: velero.io/v1
   kind: Backup
   metadata: { generateName: manual- }
   spec: { includedNamespaces: ["sample-*"], ttl: 168h }
   YAML
   ```
