# A load balancer with a group of servers behind it. Used once for the web and once for the app.

locals {
  port = 8080 # inside the container
}

resource "aws_security_group" "lb" {
  name        = "${var.name}-lb"
  description = "Load balancer. Who may reach it is decided outside this module."
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "servers" {
  name        = "${var.name}-servers"
  description = "Servers. Reached only through their load balancer."
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_egress_rule" "lb_to_servers" {
  security_group_id            = aws_security_group.lb.id
  description                  = "To its own servers"
  referenced_security_group_id = aws_security_group.servers.id
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_vpc_security_group_ingress_rule" "servers_from_lb" {
  security_group_id            = aws_security_group.servers.id
  description                  = "Only from its own load balancer"
  referenced_security_group_id = aws_security_group.lb.id
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_vpc_security_group_egress_rule" "servers_https" {
  security_group_id = aws_security_group.servers.id
  description       = "Container images, AWS and Session Manager"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_lb" "main" {
  name                       = var.name
  load_balancer_type         = "application"
  internal                   = !var.public
  security_groups            = [aws_security_group.lb.id]
  subnets                    = var.lb_subnets
  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "main" {
  name                 = var.name
  port                 = local.port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "main" {
  load_balancer_arn = aws_lb.main.arn
  port              = var.public ? 443 : 80
  protocol          = var.public ? "HTTPS" : "HTTP"
  certificate_arn   = var.public ? var.certificate_arn : null
  ssl_policy        = var.public ? "ELBSecurityPolicy-TLS13-1-2-2021-06" : null

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main.arn
  }
}

# ---------- what the servers may do ----------

resource "aws_iam_role" "servers" {
  name = "${var.name}-servers"

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}

# Only what Session Manager needs. The ready-made AmazonSSMManagedInstanceCore can also read every parameter in the account.
resource "aws_iam_role_policy" "session_manager" {
  name = "session-manager"
  role = aws_iam_role.servers.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Resource = "*"
      Action = [
        "ssm:UpdateInstanceInformation",
        "ssmmessages:CreateControlChannel",
        "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel",
        "ssmmessages:OpenDataChannel",
      ]
    }]
  })
}

resource "aws_iam_role_policy" "secret" {
  count = var.public ? 0 : 1
  name  = "read-one-secret"
  role  = aws_iam_role.servers.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "secretsmanager:GetSecretValue", Resource = var.secret_arn }]
  })
}

resource "aws_iam_instance_profile" "servers" {
  name = "${var.name}-servers"
  role = aws_iam_role.servers.name
}

# ---------- the servers ----------

data "aws_ssm_parameter" "image" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_launch_template" "main" {
  name_prefix            = "${var.name}-"
  image_id               = data.aws_ssm_parameter.image.value
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.servers.id]

  user_data = base64encode(templatefile("${path.module}/start.sh.tftpl", {
    image      = var.image
    port       = local.port
    settings   = var.settings
    secret_arn = var.secret_arn == null ? "" : var.secret_arn
  }))

  iam_instance_profile {
    arn = aws_iam_instance_profile.servers.arn
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
    # 1 means the container can't reach the server's own AWS credentials.
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      encrypted   = true
      volume_type = "gp3"
    }
  }
}

resource "aws_autoscaling_group" "main" {
  name                = var.name
  min_size            = 2
  max_size            = 4
  vpc_zone_identifier = var.server_subnets
  target_group_arns   = [aws_lb_target_group.main.arn]

  # "ELB" replaces a server when the app stops answering. "EC2" only notices when the whole machine dies.
  health_check_type         = "ELB"
  health_check_grace_period = 180

  launch_template {
    id      = aws_launch_template.main.id
    version = aws_launch_template.main.latest_version
  }

  # A new version replaces the servers a few at a time, and goes back if they don't become healthy.
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 100
      max_healthy_percentage = 150
      auto_rollback          = true
    }
  }

  # Autoscaling changes this number, so the code must not change it back.
  lifecycle {
    ignore_changes = [desired_capacity]
  }

  tag {
    key                 = "Name"
    value               = var.name
    propagate_at_launch = true
  }

  # A server needs all of these in its first minute, and nothing above mentions them.
  depends_on = [
    aws_iam_role_policy.secret,
    aws_iam_role_policy.session_manager,
    aws_lb_listener.main,
    aws_vpc_security_group_egress_rule.servers_https,
    aws_vpc_security_group_ingress_rule.servers_from_lb,
  ]
}

resource "aws_autoscaling_policy" "cpu" {
  name                   = "${var.name}-cpu"
  autoscaling_group_name = aws_autoscaling_group.main.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    target_value = 60
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
  }
}
