mock_provider "aws" {
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/homework/1234567890abcdef" }
  }

  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/homework/1234567890abcdef" }
  }

  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b"] }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-0123456789abcdef0" }
  }
}

run "network_topology" {
  command = apply

  assert {
    condition = (
      length(aws_subnet.public) == 2 &&
      length(aws_subnet.private) == 2 &&
      length(toset([for subnet in aws_subnet.public : subnet.availability_zone])) == 2 &&
      length(toset(concat(
        [for subnet in aws_subnet.public : subnet.cidr_block],
        [for subnet in aws_subnet.private : subnet.cidr_block],
      ))) == 4
    )
    error_message = "The VPC must use four distinct subnets across two Availability Zones."
  }

  assert {
    condition = alltrue([
      for slot, subnet in aws_subnet.public :
      subnet.availability_zone == aws_subnet.private[slot].availability_zone &&
      subnet.map_public_ip_on_launch &&
      !aws_subnet.private[slot].map_public_ip_on_launch &&
      aws_route_table_association.public[slot].subnet_id == subnet.id &&
      aws_route_table_association.public[slot].route_table_id == aws_route_table.public.id &&
      aws_route_table_association.private[slot].subnet_id == aws_subnet.private[slot].id &&
      aws_route_table_association.private[slot].route_table_id == aws_route_table.private.id
    ])
    error_message = "Each Availability Zone must have a correctly routed public and private subnet."
  }

  assert {
    condition = (
      aws_route.internet.route_table_id == aws_route_table.public.id &&
      aws_route.internet.gateway_id == aws_internet_gateway.main.id &&
      aws_route.internet.destination_cidr_block == "0.0.0.0/0"
    )
    error_message = "The public route table must have a default route to the internet gateway."
  }
}

run "web_and_load_balancer" {
  command = apply

  variables {
    instance1_name = "homework-east-a"
    instance2_name = "homework-east-b"
  }

  assert {
    condition = (
      aws_instance.web["first"].tags["Name"] == var.instance1_name &&
      aws_instance.web["second"].tags["Name"] == var.instance2_name &&
      alltrue([
        for slot, web in aws_instance.web :
        web.subnet_id == aws_subnet.public[slot].id &&
        web.associate_public_ip_address &&
        toset(web.vpc_security_group_ids) == toset([aws_security_group.web.id]) &&
        aws_lb_target_group_attachment.web[slot].target_id == web.id &&
        aws_lb_target_group_attachment.web[slot].target_group_arn == aws_lb_target_group.web.arn &&
        aws_lb_target_group_attachment.web[slot].port == 80
      ])
    )
    error_message = "Both named instances must have public IPs and register as HTTP targets."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.web_http.security_group_id == aws_security_group.web.id &&
      aws_vpc_security_group_ingress_rule.web_http.cidr_ipv4 == "0.0.0.0/0" &&
      aws_vpc_security_group_ingress_rule.web_http.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.web_http.from_port == 80 &&
      aws_vpc_security_group_ingress_rule.web_http.to_port == 80 &&
      !aws_lb.web.internal &&
      aws_lb.web.load_balancer_type == "application" &&
      toset(aws_lb.web.subnets) == toset([for subnet in aws_subnet.public : subnet.id]) &&
      aws_lb_listener.http.port == 80 &&
      aws_lb_listener.http.protocol == "HTTP" &&
      aws_lb_listener.http.default_action[0].target_group_arn == aws_lb_target_group.web.arn
    )
    error_message = "Public HTTP must reach an application load balancer that forwards to the web target group."
  }
}

run "database_and_outputs" {
  command = apply

  assert {
    condition = (
      aws_db_instance.mysql.engine == "mysql" &&
      aws_db_instance.mysql.port == 3306 &&
      !aws_db_instance.mysql.publicly_accessible &&
      aws_db_instance.mysql.db_subnet_group_name == aws_db_subnet_group.private.name &&
      toset(aws_db_subnet_group.private.subnet_ids) == toset([for subnet in aws_subnet.private : subnet.id]) &&
      toset(aws_db_instance.mysql.vpc_security_group_ids) == toset([aws_security_group.database.id]) &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.security_group_id == aws_security_group.database.id &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.referenced_security_group_id == aws_security_group.web.id &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.cidr_ipv4 == null &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.cidr_ipv6 == null &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.from_port == 3306 &&
      aws_vpc_security_group_ingress_rule.mysql_from_web.to_port == 3306
    )
    error_message = "The private MySQL instance must use both private subnets and allow port 3306 only from the web security group."
  }

  assert {
    condition = (
      output.instance1_public_ip == aws_instance.web["first"].public_ip &&
      output.instance2_public_ip == aws_instance.web["second"].public_ip &&
      output.load_balancer_endpoint == aws_lb.web.dns_name &&
      output.rds_endpoint == aws_db_instance.mysql.endpoint
    )
    error_message = "The required outputs must reference the two EC2 public IPs and the ALB and RDS endpoints."
  }
}
