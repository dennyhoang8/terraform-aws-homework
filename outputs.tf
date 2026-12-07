output "instance1_public_ip" {
  description = "Public IPv4 address of the first EC2 instance."
  value       = aws_instance.web["first"].public_ip
}

output "instance2_public_ip" {
  description = "Public IPv4 address of the second EC2 instance."
  value       = aws_instance.web["second"].public_ip
}

output "load_balancer_endpoint" {
  description = "Public DNS name of the Application Load Balancer."
  value       = aws_lb.web.dns_name
}

output "rds_endpoint" {
  description = "Private MySQL endpoint in hostname:port format."
  value       = aws_db_instance.mysql.endpoint
}

output "target_group_arn" {
  description = "Target group ARN for checking the health of both web servers."
  value       = aws_lb_target_group.web.arn
}
