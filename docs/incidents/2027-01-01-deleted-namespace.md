# 2027-01-01: a deleted namespace did not come back

- **Environment:** local platform on kind, one node, [run of live-test](https://github.com/INVgrimmjaw/GitOps-Platform-on-AWS/actions/runs/53247909634)
- **Command:** `scripts/drill.sh deleted-namespace`
- **Impact:** the app was gone. In the first attempt it stayed gone until the cluster was removed

**First attempt ([run](https://github.com/INVgrimmjaw/GitOps-Platform-on-AWS/actions/runs/53153714856)): failed.** After 420 seconds the app still did not answer. Argo CD repeated `namespaces "sample-local" not found`.

**Cause.** Self-heal repairs only what is missing when it starts. During a deletion the contents of a namespace disappear before the namespace itself, so the namespace was not on that list, and each retry used the same list. After the tenth attempt Argo CD would have given up on that commit for good.

**Changes.** Argo CD now creates the namespace itself before every sync, and retries have no limit ([applications.yaml](../../platform/apps/templates/applications.yaml)).

**After the change:** the namespace was gone after 33 s, and the app answered again 84 s after the deletion began.
