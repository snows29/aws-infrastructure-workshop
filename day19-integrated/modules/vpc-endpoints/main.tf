data "aws_region" "current" {}

locals {
  region = data.aws_region.current.region
}

# --- Gateway Endpoint (S3) ---
resource "aws_vpc_endpoint" "s3" {
  count = var.enable_s3_gateway ? 1 : 0

  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${local.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = var.route_table_ids
  policy            = var.s3_endpoint_policy

  tags = merge(var.tags, { Name = "${var.name}-vpce-s3" })
}

# --- Interface Endpoint用 Security Group ---
resource "aws_security_group" "endpoints" {
  name        = "${var.name}-vpce-sg"
  description = "VPC interface endpoints: HTTPS from allowed CIDRs"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-vpce-sg" })
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  for_each = var.allowed_cidr_blocks

  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

# --- Interface Endpoint ---
resource "aws_vpc_endpoint" "interface" {
  for_each = var.interface_services

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${local.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = var.private_dns_enabled

  tags = merge(var.tags, { Name = "${var.name}-vpce-${each.key}" })
}