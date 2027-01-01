# 3. Only a Git revert ends an aborted release

Date: 2027-01-01. Status: accepted.

After an abort, users are safe, but Git still asks for the bad version.

**Decision.** Nothing reverts Git automatically. The alert `ReleaseNotConverged` stays active until Argo CD reports the application as synced *and* healthy. The runbook starts with the revert.

**Why not an automatic revert?** A robot with write access to the deployment branch is a larger risk than a few minutes of an alert, and an abort because of a broken Prometheus would revert a good version.

**Consequences.** A human must act. The alert cannot be closed by waiting.
