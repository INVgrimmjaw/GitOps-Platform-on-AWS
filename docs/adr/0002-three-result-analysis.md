# 2. A canary result can be "not enough data"

Date: 2027-01-01. Status: accepted.

A success rate of 100% from two requests proves nothing. A query that returns "healthy" without traffic would promote any version at night.

**Decision.** Each measurement has three results. At least 20 requests in the last minute are required. Below that the query returns nothing, so neither the success nor the failure condition is true, and the result is *inconclusive*. Three inconclusive measurements pause the release for a human. Success rates between 95% and 99% are inconclusive too. Two failed measurements abort. If Prometheus does not answer, the measurement is an error, and repeated errors abort.

**Consequences.** Quiet environments need test traffic (`scripts/load.mjs`) or a manual decision. The alert `RolloutWaitingForDecision` makes the pause visible. The queries are tested with `promtool`, including "every request fails", where a simpler query returns nothing instead of 0%.
