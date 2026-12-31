output "addresses" {
  description = "Where each environment can be opened on the computer that runs the cluster."
  value       = { for key, e in module.environment : key => "http://${e.host}:8090" }
}
