# Procedure: restore from a backup

Use Git first. Argo CD recreates everything that is in Git, so a restore is needed only for what is not: volumes, and objects created at run time.

1. Choose a backup: `k -n velero get backups.velero.io`
2. In a clean cluster, finish the bootstrap first. Velero then finds the backups in the bucket by itself, within about a minute.
3. Restore. Objects that exist already are updated:
   ```bash
   k -n velero create -f - <<'YAML'
   apiVersion: velero.io/v1
   kind: Restore
   metadata: { generateName: restore- }
   spec: { backupName: BACKUP, existingResourcePolicy: update }
   YAML
   k -n velero get restores.velero.io -w
   ```
4. Argo CD compares the result with Git and corrects older objects. Wait for `Synced` and `Healthy`.
5. Write down the time from the start to the first good answer, in `docs/incidents/`.

**Practice:** `scripts/drill.sh restore` after `scripts/local-up.sh --with-backup`.
