output "address" {
  description = "Point your domain at this with a CNAME."
  value       = module.web.address
}
