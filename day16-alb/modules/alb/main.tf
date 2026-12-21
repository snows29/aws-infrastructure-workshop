# --- Security Group（ALB用：許可したCIDRからの受信、ターゲットSGへの送信のみ） ---
resource "aws_security_group" "this" {
  name        = "${var.name}-alb-sg"
  description = "ALB: HTTP inbound from allowed CIDRs, egress to targets only"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-alb-sg" })
}

resource "aws_vpc_security_group_ingress_rule" "listener" {
  for_each = toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.this.id
  description       = "HTTP from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = var.listener_port
  to_port           = var.listener_port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "to_targets" {
  for_each = var.target_security_group_ids

  security_group_id            = aws_security_group.this.id
  description                  = "To target ${each.key}"
  ip_protocol                  = "tcp"
  from_port                    = var.target_port
  to_port                      = var.target_port
  referenced_security_group_id = each.value
}

# --- ALB ---
resource "aws_lb" "this" {
  name                       = var.name
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [aws_security_group.this.id]
  subnets                    = var.subnet_ids
  enable_deletion_protection = var.deletion_protection
  drop_invalid_header_fields = true

  tags = merge(var.tags, { Name = var.name })
}

# --- Target Group ---
resource "aws_lb_target_group" "this" {
  name                 = "${var.name}-tg"
  vpc_id               = var.vpc_id
  protocol             = "HTTP"
  port                 = var.target_port
  target_type          = "instance"
  deregistration_delay = var.deregistration_delay_seconds

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = var.health_check_path
    matcher             = var.health_check_matcher
    interval            = var.health_check_interval_seconds
    timeout             = var.health_check_timeout_seconds
    healthy_threshold   = var.health_check_healthy_threshold
    unhealthy_threshold = var.health_check_unhealthy_threshold
  }

  tags = merge(var.tags, { Name = "${var.name}-tg" })

  lifecycle {
    precondition {
      condition     = var.health_check_timeout_seconds < var.health_check_interval_seconds
      error_message = "health_check_timeout_seconds は health_check_interval_seconds より小さくすること。"
    }
  }
}

resource "aws_lb_target_group_attachment" "this" {
  for_each = var.targets

  target_group_arn = aws_lb_target_group.this.arn
  target_id        = each.value
  port             = var.target_port
}

# --- Listener（デフォルトアクションはTarget Groupへの転送） ---
resource "aws_lb_listener" "this" {
  load_balancer_arn = aws_lb.this.arn
  port              = var.listener_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}

# --- Listener Rule（固定レスポンス。検証用） ---
resource "aws_lb_listener_rule" "fixed_response" {
  for_each = var.fixed_response_rules

  listener_arn = aws_lb_listener.this.arn
  priority     = each.value.priority

  action {
    type = "fixed-response"

    fixed_response {
      content_type = each.value.content_type
      status_code  = each.value.status_code
      message_body = each.value.message_body
    }
  }

  condition {
    path_pattern {
      values = each.value.path_patterns
    }
  }
}