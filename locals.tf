locals {
  ami_id             = data.aws_ami.joindevops.id
  private_subnet_id = split(",", data.aws_ssm_parameter.private_subnet_ids.value)[0]
  private_subnet_ids = split(",", data.aws_ssm_parameter.private_subnet_ids.value)
  sg_id = data.aws_ssm_parameter.sg_id.value

  account_id = data.aws_caller_identity.current.account_id
  backend_alb_listener_arn = data.aws_ssm_parameter.backend_alb_listener_arn.value
  frontend_alb_listener_arn = data.aws_ssm_parameter.frontend_alb_listener_arn.value
  alb_listener_arn = var.component == "frontend" ? local.frontend_alb_listener_arn : local.backend_alb_listener_arn
  host_header_prefix = var.component == "frontend" ? "${var.project}" : "${var.component}.backend-alb"
  zone_id = data.aws_route53_zone.hosted_zone.id
  vpc_id = data.aws_ssm_parameter.vpc_id.value
  domain_name = data.aws_route53_zone.hosted_zone.name
  common_name = "${ var.project }-${ var.environment }"
  common_tags = {
    Project     = "roboshop"
    Environment = "dev"
    Terraform   = true
  } 
}