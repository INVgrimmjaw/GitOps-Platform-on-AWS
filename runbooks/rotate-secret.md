# Procedure: rotate the API key

The value is set outside Terraform and Git. Terraform creates only the empty container, so the value is never in the state.

**AWS**

```bash
umask 077
node -e 'console.log(JSON.stringify({ "api-key": require("crypto").randomBytes(24).toString("hex"), revision: "r" + Math.floor(Date.now() / 1000) }))' > /tmp/value.json
aws secretsmanager put-secret-value --secret-id gitops-platform/dev/sample-api --secret-string file:///tmp/value.json
rm /tmp/value.json
```

A file is used because arguments can be seen in the process list and in the shell history.

**Local:** `scripts/drill.sh rotate-secret` does it and measures the time.

**Check.** The page, or `/api/status`, shows the new `revision`. External Secrets reads the store every minute locally and every 5 minutes on AWS. Kubernetes then updates the mounted file, usually within one or two minutes more. The pods do not restart.

**Then** revoke the old key, and not before.
