terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    random     = { source = "hashicorp/random", version = "~> 3.9" }
  }
}

locals {
  users  = toset(concat(["postgres"], keys(var.databases)))
  labels = { app = "postgres" }
}

resource "random_password" "this" {
  for_each = local.users
  length   = 32
  special  = false
}

# Services read their own password from this secret, key = database name.
resource "kubernetes_secret_v1" "passwords" {
  metadata {
    name      = "${var.application}-db"
    namespace = var.namespace
  }
  data = { for u in local.users : u => random_password.this[u].result }
}

resource "kubernetes_config_map_v1" "init" {
  metadata {
    name      = "postgres-init"
    namespace = var.namespace
  }
  # Runs only once, when the disk is empty. A database added later has to be created by hand.
  data = {
    "init.sh" = join("\n", [for d in keys(var.databases) : <<-SH
      psql -v ON_ERROR_STOP=1 -v password="$(cat /passwords/${d})" <<'SQL'
      CREATE ROLE ${d} LOGIN PASSWORD :'password';
      CREATE DATABASE ${d} OWNER ${d};
      REVOKE ALL ON DATABASE ${d} FROM PUBLIC;
      SQL
    SH
    ])
  }
}

resource "kubernetes_service_v1" "this" {
  metadata {
    name      = "postgres"
    namespace = var.namespace
  }
  spec {
    cluster_ip = "None"
    selector   = local.labels
    port {
      port = 5432
    }
  }
}

resource "kubernetes_network_policy_v1" "this" {
  metadata {
    name      = "allow-database"
    namespace = var.namespace
  }
  spec {
    pod_selector {
      match_labels = local.labels
    }
    policy_types = ["Ingress"]
    ingress {
      from {
        pod_selector {
          match_expressions {
            key      = "app"
            operator = "In"
            values   = distinct(values(var.databases))
          }
        }
      }
      ports {
        port = "5432"
      }
    }
  }
}

resource "kubernetes_stateful_set_v1" "this" {
  metadata {
    name      = "postgres"
    namespace = var.namespace
    labels    = local.labels
  }
  spec {
    service_name = kubernetes_service_v1.this.metadata[0].name
    replicas     = 1
    selector {
      match_labels = local.labels
    }
    template {
      metadata {
        labels = local.labels
      }
      spec {
        automount_service_account_token = false
        enable_service_links            = false
        security_context {
          run_as_non_root = true
          run_as_user     = 70
          run_as_group    = 70
          fs_group        = 70
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }
        container {
          name  = "postgres"
          image = "postgres:17-alpine@sha256:84962f84a57fd2e6333de040999ad81cb6497e10bbf428579955fec06c5db325"
          port {
            container_port = 5432
          }
          env {
            name  = "PGDATA"
            value = "/var/lib/postgresql/data/pgdata"
          }
          env {
            name  = "POSTGRES_PASSWORD_FILE"
            value = "/passwords/postgres"
          }
          resources {
            requests = { cpu = "50m", memory = "256Mi" }
            limits   = { cpu = "1", memory = "256Mi" }
          }
          startup_probe {
            exec {
              command = ["pg_isready", "-h", "127.0.0.1", "-U", "postgres"]
            }
            period_seconds    = 2
            failure_threshold = 60
          }
          readiness_probe {
            exec {
              command = ["pg_isready", "-h", "127.0.0.1", "-U", "postgres"]
            }
            period_seconds = 5
          }
          liveness_probe {
            exec {
              command = ["pg_isready", "-h", "127.0.0.1", "-U", "postgres"]
            }
            timeout_seconds   = 5
            failure_threshold = 6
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
            name       = "data"
            mount_path = "/var/lib/postgresql/data"
          }
          volume_mount {
            name       = "init"
            mount_path = "/docker-entrypoint-initdb.d"
          }
          volume_mount {
            name       = "passwords"
            mount_path = "/passwords"
            read_only  = true
          }
          volume_mount {
            name       = "run"
            mount_path = "/var/run/postgresql"
          }
          volume_mount {
            name       = "tmp"
            mount_path = "/tmp"
          }
        }
        volume {
          name = "init"
          config_map {
            name = kubernetes_config_map_v1.init.metadata[0].name
          }
        }
        volume {
          name = "passwords"
          secret {
            secret_name  = kubernetes_secret_v1.passwords.metadata[0].name
            default_mode = "0440"
          }
        }
        volume {
          name = "run"
          empty_dir {}
        }
        volume {
          name = "tmp"
          empty_dir {}
        }
      }
    }
    volume_claim_template {
      metadata {
        name = "data"
      }
      spec {
        access_modes = ["ReadWriteOnce"]
        resources {
          requests = { storage = "1Gi" }
        }
      }
    }
  }
}
