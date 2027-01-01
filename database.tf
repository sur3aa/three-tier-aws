resource "aws_security_group" "database" {
  name        = "${var.name}-database"
  description = "Postgres from the app servers only. Nothing out."
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "app_to_database" {
  security_group_id            = aws_security_group.database.id
  description                  = "Only the app servers"
  referenced_security_group_id = module.app.server_security_group
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "app_to_database" {
  security_group_id            = module.app.server_security_group
  description                  = "To the database"
  referenced_security_group_id = aws_security_group.database.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_db_subnet_group" "main" {
  name       = var.name
  subnet_ids = [for s in aws_subnet.database : s.id]
}

resource "aws_db_parameter_group" "main" {
  name   = "${var.name}-postgres17"
  family = "postgres17"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}

resource "aws_db_instance" "main" {
  identifier             = var.name
  engine                 = "postgres"
  engine_version         = "17"
  instance_class         = "db.t4g.micro"
  allocated_storage      = 20
  max_allocated_storage  = 100
  storage_encrypted      = true
  db_name                = "app"
  username               = "app_admin"
  db_subnet_group_name   = aws_db_subnet_group.main.name
  parameter_group_name   = aws_db_parameter_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  # AWS makes the password, keeps it in Secrets Manager and changes it. It is never in the code or the state.
  manage_master_user_password = true

  multi_az                  = var.keep_database_safe
  backup_retention_period   = var.keep_database_safe ? 14 : 1
  deletion_protection       = var.keep_database_safe
  skip_final_snapshot       = !var.keep_database_safe
  final_snapshot_identifier = "${var.name}-last"
}
