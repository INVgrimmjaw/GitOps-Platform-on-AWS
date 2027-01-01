# 5. No public load balancer in v1

Date: 2027-01-01. Status: accepted.

A public endpoint needs a domain name and a certificate. Without them, the sample app and its traffic would be open to everyone over plain HTTP.

**Decision.** On EKS, Traefik has only a cluster-internal address. `scripts/cloud-open.sh` reaches it through the Kubernetes API, which accepts only the listed addresses.

**Consequences.** No load balancer costs, and no load balancer that Kubernetes creates behind Terraform's back. Nobody else can see the application. **Planned:** a Network Load Balancer with TLS, when there is a domain name.
