terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
  }
}

locals {
  sizes = {
    small  = { memory = "1Gi", cpu = "500m", pods = 5 }
    medium = { memory = "4Gi", cpu = "2", pods = 20 }
  }
  size = local.sizes[var.size]
  host = "${var.application}-${var.environment}.localhost"
  ns   = kubernetes_namespace_v1.this.metadata[0].name
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name = "${var.team}-${var.application}-${var.environment}"
    labels = {
      team        = var.team
      application = var.application
      environment = var.environment
      # Kubernetes itself refuses containers that run as root or ask for extra privileges.
      "pod-security.kubernetes.io/enforce" = "restricted"
    }
  }
}

resource "kubernetes_resource_quota_v1" "this" {
  metadata {
    name      = "budget"
    namespace = local.ns
  }
  spec {
    hard = {
      "limits.memory" = local.size.memory
      "requests.cpu"  = local.size.cpu
      "pods"          = local.size.pods
    }
  }
}

# Nothing may come in, unless one of the rules below allows it.
resource "kubernetes_network_policy_v1" "deny" {
  metadata {
    name      = "deny-by-default"
    namespace = local.ns
  }
  spec {
    pod_selector {}
    policy_types = ["Ingress"]
  }
}

resource "kubernetes_network_policy_v1" "inside" {
  metadata {
    name      = "allow-inside"
    namespace = local.ns
  }
  spec {
    pod_selector {
      match_expressions {
        key      = "app"
        operator = "NotIn"
        values   = ["postgres"]
      }
    }
    policy_types = ["Ingress"]
    ingress {
      from {
        pod_selector {}
      }
    }
  }
}

resource "kubernetes_network_policy_v1" "gateway" {
  metadata {
    name      = "allow-gateway"
    namespace = local.ns
  }
  spec {
    pod_selector {
      match_labels = { app = var.entry.service }
    }
    policy_types = ["Ingress"]
    ingress {
      from {
        namespace_selector {
          match_labels = { "kubernetes.io/metadata.name" = var.gateway }
        }
      }
    }
  }
}

resource "kubernetes_ingress_v1" "this" {
  metadata {
    name      = "entry"
    namespace = local.ns
  }
  spec {
    ingress_class_name = "platform"
    rule {
      host = local.host
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = var.entry.service
              port {
                number = var.entry.port
              }
            }
          }
        }
      }
    }
  }
}
