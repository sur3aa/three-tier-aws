# Internet -> web tier -> app tier -> database. Each part accepts traffic only from the one before it.

module "web" {
  source          = "./tier"
  name            = "${var.name}-web"
  vpc_id          = aws_vpc.main.id
  public          = true
  certificate_arn = var.certificate_arn
  lb_subnets      = [for s in aws_subnet.public : s.id]
  server_subnets  = [for s in aws_subnet.private : s.id]
  instance_type   = var.instance_type
  image           = var.web_image
  settings        = { APP_URL = "http://${module.app.address}" }
}

module "app" {
  source         = "./tier"
  name           = "${var.name}-app"
  vpc_id         = aws_vpc.main.id
  public         = false
  lb_subnets     = [for s in aws_subnet.private : s.id]
  server_subnets = [for s in aws_subnet.private : s.id]
  instance_type  = var.instance_type
  image          = var.app_image
  secret_arn     = aws_db_instance.main.master_user_secret[0].secret_arn
  settings = {
    DB_HOST = aws_db_instance.main.address
    DB_NAME = aws_db_instance.main.db_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "internet_to_web" {
  security_group_id = module.web.lb_security_group
  description       = "HTTPS from anyone"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "web_to_app" {
  security_group_id            = module.app.lb_security_group
  description                  = "Only the web servers"
  referenced_security_group_id = module.web.server_security_group
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "web_to_app" {
  security_group_id            = module.web.server_security_group
  description                  = "To the app tier"
  referenced_security_group_id = module.app.lb_security_group
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}
