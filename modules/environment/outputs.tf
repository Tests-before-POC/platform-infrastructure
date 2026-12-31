output "namespace" {
  value = local.ns
}
output "route" {
  description = "Entry for the gateway."
  value       = { host = local.host, url = "http://${var.entry.service}.${local.ns}.svc.cluster.local:${var.entry.port}" }
}
