terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
  }
}

locals {
  name = "${var.team}-${var.application}"
  repo = "https://github.com/${var.organisation}/${var.config_repo}.git"
  path = var.folder == "" ? "" : "${var.folder}/"
}

# What the team may deploy, and where: only from its own repository and only to its own namespaces.
# Network rules, limits and passwords belong to the platform, so they are not on the list.
resource "kubernetes_manifest" "project" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "AppProject"
    metadata   = { name = local.name, namespace = "argocd" }
    spec = {
      description  = "${var.application}, owned by ${var.team}"
      sourceRepos  = [local.repo]
      destinations = [for e in var.environments : { server = "https://kubernetes.default.svc", namespace = "${local.name}-${e}" }]
      namespaceResourceWhitelist = [
        { group = "apps", kind = "Deployment" },
        { group = "", kind = "Service" },
        { group = "", kind = "ConfigMap" },
      ]
    }
  }
}

# One Argo CD application per envs/<env>/image.yaml. The first promotion creates that file,
# so an ordered environment stays empty until something is promoted to it.
resource "kubernetes_manifest" "applications" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "ApplicationSet"
    metadata   = { name = local.name, namespace = "argocd" }
    spec = {
      goTemplate        = true
      goTemplateOptions = ["missingkey=error"]
      # A file deleted by mistake stops the updates, but the running application stays.
      syncPolicy = { preserveResourcesOnDeletion = true }
      generators = [{
        git = {
          repoURL             = local.repo
          revision            = "main"
          requeueAfterSeconds = 60
          files               = [for e in var.environments : { path = "${local.path}envs/${e}/image.yaml" }]
        }
      }]
      template = {
        metadata = { name = "${local.name}-{{ .path.basename }}" }
        spec = {
          project = kubernetes_manifest.project.manifest.metadata.name
          source = {
            repoURL        = local.repo
            targetRevision = "main"
            path           = "chart"
            helm = {
              valueFiles = [
                "../${local.path}base/values.yaml",
                "../${local.path}envs/{{ .path.basename }}/values.yaml",
                "../${local.path}envs/{{ .path.basename }}/image.yaml",
              ]
            }
          }
          destination = { server = "https://kubernetes.default.svc", namespace = "${local.name}-{{ .path.basename }}" }
          syncPolicy  = { automated = { prune = true, selfHeal = true } }
        }
      }
    }
  }
}
