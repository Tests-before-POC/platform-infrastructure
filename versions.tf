terraform {
  required_version = "~> 1.17.0"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    random     = { source = "hashicorp/random", version = "~> 3.9" }
  }
  # The state holds database passwords, so it stays in the cluster and never reaches Git or GitHub Actions.
  backend "kubernetes" {
    secret_suffix = "platform"
    namespace     = "platform-system"
  }
}
