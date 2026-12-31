# Orders that break a rule have to be refused before anybody looks at them.
mock_provider "kubernetes" {}

variables {
  team        = "team-a"
  application = "hello"
  environment = "test"
  size        = "small"
  entry       = { service = "api", port = 80 }
}

run "correct_order" {
  command = plan
  module { source = "./modules/environment" }
  assert {
    condition     = output.route.host == "hello-test.localhost"
    error_message = "Wrong address."
  }
  assert {
    condition     = kubernetes_namespace_v1.this.metadata[0].labels["pod-security.kubernetes.io/enforce"] == "restricted"
    error_message = "Containers running as root have to be refused."
  }
}

run "unknown_environment" {
  command = plan
  module { source = "./modules/environment" }
  variables { environment = "sandbox" }
  expect_failures = [var.environment]
}

run "too_big" {
  command = plan
  module { source = "./modules/environment" }
  variables { size = "huge" }
  expect_failures = [var.size]
}

run "wrong_name" {
  command = plan
  module { source = "./modules/environment" }
  variables { application = "Hello_World" }
  expect_failures = [var.application]
}

run "repository_outside_the_organisation" {
  command = plan
  module { source = "./modules/application" }
  variables {
    environments = ["test"]
    config_repo  = "https://example.com/other"
  }
  expect_failures = [var.config_repo]
}

run "team_repository_with_a_folder" {
  command = plan
  module { source = "./modules/application" }
  variables {
    environments = ["test"]
    config_repo  = "team-c-config"
    folder       = "notes"
  }
  assert {
    condition     = kubernetes_manifest.applications.manifest.spec.generators[0].git.files[0].path == "notes/envs/test/image.yaml"
    error_message = "Argo CD has to read only the folder of this application."
  }
  assert {
    condition     = kubernetes_manifest.applications.manifest.spec.syncPolicy.preserveResourcesOnDeletion
    error_message = "A deleted file must not delete a running application."
  }
}

run "folder_outside_the_application" {
  command = plan
  module { source = "./modules/application" }
  variables {
    environments = ["test"]
    config_repo  = "team-c-config"
    folder       = "../other"
  }
  expect_failures = [var.folder]
}

run "database_name_with_sql" {
  command = plan
  module { source = "./modules/postgres" }
  variables {
    namespace = "team-a-hello-test"
    databases = { "x; drop" = "api" }
  }
  expect_failures = [var.databases]
}
