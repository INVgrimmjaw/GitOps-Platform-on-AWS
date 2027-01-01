# Runbooks

Each alert links to one file here through its `runbook` annotation. `scripts/validate.sh alerts` fails if a file is missing.

Commands use `k` for the platform cluster. Your default kubeconfig is not involved:

```bash
alias k="kubectl --kubeconfig $PWD/.local/kubeconfig"        # local
alias k="kubectl --kubeconfig $PWD/.local/dev/kubeconfig"    # EKS
k config current-context                                     # check before you change anything
```

Change the cluster through Git. The commands below only read, unless the text says otherwise.

| Alert | Severity | Runbook |
|---|---|---|
| ApiErrorBudgetBurnFast, Medium, Slow | page, page, ticket | [api-error-budget-burn](api-error-budget-burn.md) |
| ApiLatencyHigh | page | [api-latency-high](api-latency-high.md) |
| ApiMetricsMissing | page | [api-metrics-missing](api-metrics-missing.md) |
| RolloutAborted | page | [rollout-aborted](rollout-aborted.md) |
| ReleaseNotConverged | page | [release-not-converged](release-not-converged.md) |
| RolloutWaitingForDecision | ticket | [rollout-waiting](rollout-waiting.md) |
| DeliveryMetricsMissing | ticket | [delivery-metrics-missing](delivery-metrics-missing.md) |
| PolicyEngineDown | page | [policy-engine-down](policy-engine-down.md) |
| SecretSyncFailed | ticket | [secret-sync-failed](secret-sync-failed.md) |
| BackupFailed, BackupTooOld | ticket | [backup-failed](backup-failed.md) |

Procedures: [rotate-secret](rotate-secret.md), [restore-backup](restore-backup.md), [cloud-down-stuck](cloud-down-stuck.md).
