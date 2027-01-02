variable "name" {
  description = "Short name used for every resource."
  type        = string
  default     = "shop"

  validation {
    condition     = length(var.name) >= 2 && length(var.name) <= 15 && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name)) && !startswith(var.name, "internal-")
    error_message = "Use 2 to 15 lowercase letters, numbers and single hyphens, starting with a letter and not with internal-. AWS refuses the rest, some of it only halfway through."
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
    condition     = length(var.zones) >= 2 && length(distinct(var.zones)) == length(var.zones)
    error_message = "Give at least two zones, each of them once."
  }

  validation {
    condition     = alltrue([for zone in var.zones : can(regex("^${var.region}[a-f]$", zone))])
    error_message = "Every zone must be in the region, such as ap-southeast-2a."
  }
}

variable "certificate_arn" {
  description = "ACM certificate for the public address. Without one the site would have to run on plain HTTP."
  type        = string

  validation {
    condition     = startswith(var.certificate_arn, "arn:aws:acm:${var.region}:")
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
  description = "Intel or AMD. The server image is x86, so Graviton types such as t4g can't start it."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = !can(regex("^(a1|[a-z]+[0-9]+g[a-z]*)[.]", var.instance_type))
    error_message = "That type has an Arm processor and the server image is x86. Use one such as t3.micro."
  }
}

variable "keep_database_safe" {
  description = "Turn off only for a practice copy that you are about to delete."
  type        = bool
  default     = true
}
