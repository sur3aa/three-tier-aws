variable "name" {
  description = "Short name used for every resource."
  type        = string
  default     = "shop"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,14}$", var.name))
    error_message = "Use 2 to 15 lowercase letters, numbers or hyphens. AWS limits load balancer names to 32."
  }
}

variable "region" {
  type    = string
  default = "ap-southeast-2"
}

variable "zones" {
  description = "Two or more zones, so losing one doesn't take the site down."
  type        = list(string)
  default     = ["ap-southeast-2a", "ap-southeast-2b"]

  validation {
    condition     = length(distinct(var.zones)) >= 2
    error_message = "Give at least two different zones."
  }
}

variable "certificate_arn" {
  description = "ACM certificate for the public address. Without one the site would have to run on plain HTTP."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:acm:", var.certificate_arn))
    error_message = "Give the ARN of an ACM certificate in the same region."
  }
}

variable "web_image" {
  description = "Container for the web tier, with a fixed version. Listens on 8080 and answers /health."
  type        = string

  validation {
    condition     = can(regex("(:[^:/]+|@sha256:[0-9a-f]{64})$", var.web_image)) && !endswith(var.web_image, ":latest")
    error_message = "Use a fixed version, not latest. Otherwise two servers can run different code."
  }
}

variable "app_image" {
  description = "Container for the app tier, with a fixed version. Listens on 8080 and answers /health."
  type        = string

  validation {
    condition     = can(regex("(:[^:/]+|@sha256:[0-9a-f]{64})$", var.app_image)) && !endswith(var.app_image, ":latest")
    error_message = "Use a fixed version, not latest. Otherwise two servers can run different code."
  }
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "keep_database_safe" {
  description = "Turn off only for a practice copy that you are about to delete."
  type        = bool
  default     = true
}
