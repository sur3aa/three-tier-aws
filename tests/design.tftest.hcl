# A pretend AWS: no account, no cost. Each test is named after a mistake it stops.
mock_provider "aws" {
  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:ap-southeast-2:123456789012:loadbalancer/app/mock/1"
      dns_name = "mock.elb.amazonaws.com"
    }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-2:123456789012:targetgroup/mock/1" }
  }
  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::123456789012:instance-profile/mock" }
  }
  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }
  mock_resource "aws_db_instance" {
    defaults = {
      address = "mock.rds.amazonaws.com"
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:ap-southeast-2:123456789012:secret:mock"
        secret_status = "active"
        kms_key_id    = "mock"
      }]
    }
  }
}

variables {
  certificate_arn = "arn:aws:acm:ap-southeast-2:123456789012:certificate/mock"
  web_image       = "example/web:1.0.0"
  app_image       = "example/app:1.0.0"
}

run "the_app_tier_is_not_on_the_internet" {
  command = apply
  assert {
    condition     = module.app.is_internal && !module.web.is_internal
    error_message = "Only the web tier may have a public load balancer."
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.web_to_app.cidr_ipv4 == null && aws_vpc_security_group_ingress_rule.web_to_app.referenced_security_group_id == module.web.server_security_group
    error_message = "The app tier must accept traffic from the web servers only."
  }
}

run "the_database_is_shared_and_private" {
  command = apply
  assert {
    condition     = !aws_db_instance.main.publicly_accessible && aws_db_instance.main.storage_encrypted
    error_message = "The database must be private and encrypted."
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_to_database.referenced_security_group_id == module.app.server_security_group
    error_message = "Only the app servers may reach the database."
  }
  assert {
    condition     = aws_db_instance.main.multi_az && aws_db_instance.main.deletion_protection && aws_db_instance.main.backup_retention_period >= 7
    error_message = "By default the database must survive a zone, a slip and a bad week."
  }
}

run "settings_reach_the_servers" {
  command = apply
  assert {
    condition     = strcontains(base64decode(module.app.user_data), "DB_HOST=mock.rds.amazonaws.com")
    error_message = "The app servers must be told where the database is."
  }
  assert {
    condition     = strcontains(base64decode(module.web.user_data), "APP_URL=http://mock.elb.amazonaws.com")
    error_message = "The web servers must be told where the app is."
  }
  assert {
    condition     = !strcontains(base64decode(module.app.user_data), "$${") && !strcontains(base64decode(module.web.user_data), "%%{")
    error_message = "A template was sent without being filled in."
  }
}

run "no_password_in_the_start_script" {
  command = apply
  assert {
    condition     = aws_db_instance.main.manage_master_user_password && aws_db_instance.main.password == null
    error_message = "AWS must make and keep the password."
  }
}

run "servers_read_one_secret_and_nothing_else" {
  command = apply
  assert {
    condition     = !anytrue([for policy in concat(module.web.server_policies, module.app.server_policies) : can(regex("ssm:(Get|\\*)|:\\*\"|\"\\*\"[],]", replace(policy, "\"Resource\":\"*\"", "")))])
    error_message = "The servers may open a session, and not read parameters or do everything."
  }
  assert {
    condition     = !anytrue([for policy in module.web.server_policies : strcontains(policy, "secretsmanager")])
    error_message = "The web servers have no business with the database password."
  }
}

run "a_broken_app_is_replaced" {
  command = apply
  assert {
    condition     = module.app.health_check_type == "ELB" && module.web.health_check_type == "ELB"
    error_message = "Servers must be judged by whether the app answers."
  }
}

run "one_zone_is_refused" {
  command = plan
  variables { zones = ["ap-southeast-2a", "ap-southeast-2a"] }
  expect_failures = [var.zones]
}

run "latest_is_refused" {
  command = plan
  variables { app_image = "example/app:latest" }
  expect_failures = [var.app_image]
}

run "an_image_without_a_version_is_refused" {
  command = plan
  variables { web_image = "registry.example.com:5000/web" }
  expect_failures = [var.web_image]
}

# ---------- things AWS would refuse halfway through ----------

run "the_same_zone_twice_is_refused" {
  command = plan
  variables { zones = ["ap-southeast-2a", "ap-southeast-2a", "ap-southeast-2b"] }
  expect_failures = [var.zones]
}

run "zones_from_another_region_are_refused" {
  command = plan
  variables { zones = ["us-east-1a", "us-east-1b"] }
  expect_failures = [var.zones]
}

run "a_certificate_from_another_region_is_refused" {
  command = plan
  variables { certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/mock" }
  expect_failures = [var.certificate_arn]
}

run "a_name_with_two_hyphens_in_a_row_is_refused" {
  command = plan
  variables { name = "my--shop" }
  expect_failures = [var.name]
}

run "a_name_that_ends_with_a_hyphen_is_refused" {
  command = plan
  variables { name = "shop-" }
  expect_failures = [var.name]
}

run "a_server_type_the_image_cannot_start_on_is_refused" {
  command = plan
  variables { instance_type = "t4g.micro" }
  expect_failures = [var.instance_type]
}

run "the_order_of_the_zones_does_not_move_any_subnet" {
  command = plan
  variables { zones = ["ap-southeast-2c", "ap-southeast-2a"] }
  assert {
    condition     = aws_subnet.database["ap-southeast-2a"].cidr_block == "10.30.20.0/24" && aws_subnet.database["ap-southeast-2c"].cidr_block == "10.30.22.0/24"
    error_message = "A zone must keep its addresses, or adding one would rebuild the database's network."
  }
}
