# One entrance for all applications. The address in the browser decides where the traffic goes.
terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
  }
}

locals {
  labels = { app = "gateway" }
  ns     = kubernetes_namespace_v1.this.metadata[0].name
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = "platform-gateway"
    labels = { "pod-security.kubernetes.io/enforce" = "restricted" }
  }
}

resource "kubernetes_service_account_v1" "this" {
  metadata {
    name      = "gateway"
    namespace = local.ns
  }
}

resource "kubernetes_cluster_role_v1" "this" {
  metadata {
    name = "platform-gateway"
  }
  rule {
    api_groups = [""]
    resources  = ["services", "nodes", "namespaces"]
    verbs      = ["get", "list", "watch"]
  }
  rule {
    api_groups = ["discovery.k8s.io"]
    resources  = ["endpointslices"]
    verbs      = ["get", "list", "watch"]
  }
  rule {
    api_groups = ["networking.k8s.io"]
    resources  = ["ingresses", "ingressclasses"]
    verbs      = ["get", "list", "watch"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "this" {
  metadata {
    name = "platform-gateway"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.this.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.this.metadata[0].name
    namespace = local.ns
  }
}

resource "kubernetes_ingress_class_v1" "this" {
  metadata {
    name = "platform"
  }
  spec {
    controller = "traefik.io/ingress-controller"
  }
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
        labels = local.labels
      }
      spec {
        service_account_name = kubernetes_service_account_v1.this.metadata[0].name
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
            "--providers.kubernetesingress=true",
            "--providers.kubernetesingress.ingressclass=platform",
            "--providers.kubernetesingress.disableclusterscoperesources=false",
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
        }
      }
    }
  }
  depends_on = [kubernetes_cluster_role_binding_v1.this]
}

output "namespace" {
  value = local.ns
}
