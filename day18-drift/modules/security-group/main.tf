resource "aws_security_group" "this" {
  name        = var.name
  description = "${var.name} security group"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = var.name })
}

# ルールは、1本ごとに独立したリソースとして管理する
resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.ingress_rules

  security_group_id = aws_security_group.this.id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4

  tags = merge(var.tags, { Name = "${var.name}-${each.key}" })
}