variable "name" { type = string }
variable "vpc_id" { type = string }
variable "lb_subnets" { type = list(string) }
variable "server_subnets" { type = list(string) }
variable "instance_type" { type = string }
variable "image" { type = string }

variable "public" {
  description = "True puts the load balancer on the internet, with HTTPS."
  type        = bool
}

variable "certificate_arn" {
  type    = string
  default = null
}

variable "secret_arn" {
  description = "A secret the servers may read, and hand to the container."
  type        = string
  default     = null
}

variable "settings" {
  description = "Environment variables for the container. Not for passwords."
  type        = map(string)
  default     = {}
}
