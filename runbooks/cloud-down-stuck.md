# cloud-down does not finish

**Costs continue until this is solved.** Work from top to bottom.

1. An application is not deleted: it waits for its resources.
   ```bash
   k -n argocd get applications
   k -n argocd get application NAME -o jsonpath='{.status.conditions}'
   ```
2. A namespace stays in `Terminating`: an object still has a finalizer, and its controller is already gone.
   ```bash
   k get namespace NAME -o jsonpath='{.status.conditions[?(@.type=="NamespaceContentRemaining")].message}'
   ```
   Remove the finalizer of that object. This is safe here, because the whole cluster is deleted next.
3. Volumes stay: `k get pv`. Delete the claims. If the EBS controller is gone, delete the volumes in AWS after Terraform is done.
4. `terraform destroy` cannot delete the VPC: something outside Terraform uses it, usually a network interface.
   ```bash
   aws ec2 describe-network-interfaces --filters Name=vpc-id,Values=VPC_ID --query 'NetworkInterfaces[].[NetworkInterfaceId,Description]' --output table
   ```
5. Run `scripts/cloud-down.sh` again. It continues where it stopped, and searches for leftovers at the end.
6. On the next day, check the AWS Billing page. It is the only complete answer.
