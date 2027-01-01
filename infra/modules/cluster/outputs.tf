output "name" {
  value = aws_eks_cluster.this.name
}

output "node_group_id" {
  value = aws_eks_node_group.this.id
}
