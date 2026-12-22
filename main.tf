resource "aws_instance" "main" {
  ami                    = local.ami_id
  instance_type          = var.instance_type
  subnet_id              = local.private_subnet_id
  vpc_security_group_ids = [local.sg_id]
 
  tags = merge(
    local.common_tags,
    {
      Name = "${ local.common_name }-${ var.component }"
    }
  )
}

resource "terraform_data" "main" {
   input = aws_instance.main.id

  triggers_replace = [
    aws_instance.main.id
  ]

  connection {
    type     = "ssh"
    user     = "ec2-user"
    password = "DevOps321"
    host     = aws_instance.main.private_ip
  }

  provisioner "file" {
    source      = "${path.module}/bootstrap.sh"
    destination = "/tmp/bootstrap.sh"

  }
  provisioner "remote-exec" {
    inline = [
      "chmod +x /tmp/bootstrap.sh",
      "sudo sh /tmp/bootstrap.sh ${var.component} ${var.environment} ${var.app_version}"
    ]
  }

}

resource "aws_ec2_instance_state" "main" {
  instance_id = terraform_data.main.output
  state = "stopped"

}

resource "aws_ami_from_instance" "main" {
  name = "${local.common_name}-${var.component}-${var.app_version}-${aws_instance.main.id}" # roboshop-dev-version-instance_id
  source_instance_id = aws_ec2_instance_state.main.instance_id

  tags = merge(
    local.common_tags,
    {
      Name = "${local.common_name}-${var.component}-${var.app_version}-${aws_instance.main.id}" 
    }
  )
}

resource "aws_launch_template" "main" {
  name = "${local.common_name}-${var.component}"
  image_id = aws_ami_from_instance.main.id
  instance_initiated_shutdown_behavior = "terminate"
  instance_type = var.instance_type
  vpc_security_group_ids = [local.sg_id]
  update_default_version = true

  tag_specifications {
    resource_type = "instance"

  tags = merge(
    local.common_tags,
    {
      Name = "${local.common_name}-${var.component}" 
    }
  )
  }

  tag_specifications {
  resource_type = "volume"

  tags = merge(
    local.common_tags,
    {
      Name = "${local.common_name}-${var.component}" 
    }
  )
  }
}

resource "aws_lb_target_group" "main" {
  name        = "${local.common_name}-${var.component}" 
  target_type = "instance"
  port        = var.component == "frontend" ? 80 : 8080
  protocol    = "HTTP"
  vpc_id      = local.vpc_id
  deregistration_delay = 10

  health_check {
    healthy_threshold = 2
    interval = 10
    matcher = "200-299"
    path = var.component == "frontend" ? "/" : "/health"
    port = var.component == "frontend" ? 80 : 8080
    protocol = "HTTP"
    timeout = 5
    unhealthy_threshold = 2
  }
}

resource "aws_autoscaling_group" "main" {
  name                      = "${local.common_name}-${var.component}"
  max_size                  = 5
  min_size                  = 1
  health_check_grace_period = 120
  health_check_type         = "ELB"
  desired_capacity          = 4
  force_delete              = true
  
  launch_template {
    id = aws_launch_template.main.id
    version = "$Latest"
  }
  vpc_zone_identifier       = local.private_subnet_ids

  target_group_arns = [aws_lb_target_group.main.arn]

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
    triggers = ["launch_template"]
  }

  dynamic "tag" {
    for_each = merge(
      local.common_tags,
      {
        Name = "${local.common_name}-${var.component}"
      }
    )
    content {
      key = tag.key
      value = tag.value
      propagate_at_launch = true
    }
  }

  timeouts {
    delete = "15m"
  }
}

resource "aws_autoscaling_policy" "main" {
  name = "${local.common_name}-${var.component}"
  autoscaling_group_name = aws_autoscaling_group.main.name
  policy_type = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 40.0
  }
  
}

resource "aws_lb_listener_rule" "main" {
  listener_arn = local.alb_listener_arn

  priority     = var.rule_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main.arn
  }

  condition {
    host_header {
      values = ["${local.host_header_prefix}-${var.environment}.${local.domain_name}"]
    }
  }
}

resource "terraform_data" "delete_instance" {
  input = {
    instance_id = aws_instance.main.id
    policy_arn  = aws_autoscaling_policy.main.arn # Creates an implicit per-key dependency
  }

  provisioner "local-exec" {
    command = "aws ec2 terminate-instances --instance-ids ${self.input.instance_id}"
  }
}