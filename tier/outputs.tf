output "address" { value = aws_lb.main.dns_name }
output "lb_security_group" { value = aws_security_group.lb.id }
output "server_security_group" { value = aws_security_group.servers.id }
output "user_data" { value = aws_launch_template.main.user_data }
output "server_policies" {
  value = concat([aws_iam_role_policy.session_manager.policy], aws_iam_role_policy.secret[*].policy)
}
output "is_internal" { value = aws_lb.main.internal }
output "health_check_type" { value = aws_autoscaling_group.main.health_check_type }
