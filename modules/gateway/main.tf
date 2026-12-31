# One entrance for all applications. The address in the browser decides where the traffic goes.
terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
  }
}

variable "routes" {
  type        = map(object({ host = string, url = string }))
  description = "Address in the browser => service in the cluster."
}

locals {
  labels = { app = "gateway" }
  ns     = kubernetes_namespace_v1.this.metadata[0].name
  routes = yamlencode(length(var.routes) == 0 ? {} : { http = {
    routers  = { for name, r in var.routes : name => { rule = "Host(`${r.host}`)", service = name, entryPoints = ["web"] } }
    services = { for name, r in var.routes : name => { loadBalancer = { servers = [{ url = r.url }] } } }
  } })
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = "platform-gateway"
    labels = { "pod-security.kubernetes.io/enforce" = "restricted" }
  }
}

# The list of addresses comes from the orders. The gateway does not ask Kubernetes for anything,
# so it needs no permissions. (Its own discovery mode would require reading every secret in the cluster.)
resource "kubernetes_config_map_v1" "routes" {
  metadata {
    name      = "routes"
    namespace = local.ns
  }
  data = { "routes.yaml" = local.routes }
}

resource "kubernetes_service_v1" "this" {
  metadata {
    name      = "gateway"
    namespace = local.ns
  }
  spec {
    type     = "NodePort"
    selector = local.labels
    port {
      port        = 80
      target_port = "web"
      node_port   = 30090
    }
  }
}

resource "kubernetes_deployment_v1" "this" {
  metadata {
    name      = "gateway"
    namespace = local.ns
    labels    = local.labels
  }
  spec {
    replicas = 1
    selector {
      match_labels = local.labels
    }
    template {
      metadata {
        labels      = local.labels
        annotations = { "platform/routes" = sha256(local.routes) } # new addresses restart the gateway
      }
      spec {
        automount_service_account_token = false
        enable_service_links            = false
        security_context {
          run_as_non_root = true
          run_as_user     = 65532
          run_as_group    = 65532
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }
        container {
          name  = "traefik"
          image = "traefik:v3.8.3@sha256:1b619d8d1a5b81c0669c88bb131d09e8fbf578f5105e6d4bc516121ef7db0a09"
          args = [
            "--global.checknewversion=false",
            "--global.sendanonymoususage=false",
            "--entrypoints.web.address=:8000",
            "--entrypoints.health.address=:8001",
            "--ping.entrypoint=health",
            "--providers.file.directory=/routes",
          ]
          port {
            name           = "web"
            container_port = 8000
          }
          port {
            name           = "health"
            container_port = 8001
          }
          resources {
            requests = { cpu = "50m", memory = "64Mi" }
            limits   = { cpu = "1", memory = "128Mi" }
          }
          readiness_probe {
            http_get {
              path = "/ping"
              port = "health"
            }
          }
          liveness_probe {
            http_get {
              path = "/ping"
              port = "health"
            }
          }
          security_context {
            run_as_non_root            = true
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }
          volume_mount {
            name       = "routes"
            mount_path = "/routes"
            read_only  = true
          }
        }
        volume {
          name = "routes"
          config_map {
            name = kubernetes_config_map_v1.routes.metadata[0].name
          }
        }
      }
    }
  }
}
