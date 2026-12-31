# One file orders/<team>/<application>.yaml is one order. Teams change only those files.
locals {
  orders = {
    for f in fileset("${path.module}/orders", "*/*.yaml") :
    replace(trimsuffix(f, ".yaml"), "/", "-") => merge(
      yamldecode(file("${path.module}/orders/${f}")),
      { team = dirname(f), application = trimsuffix(basename(f), ".yaml") }
    )
  }
  environments = merge([
    for key, o in local.orders : { for e in o.environments : "${key}-${e}" => merge(o, { environment = e }) }
  ]...)
}

module "gateway" {
  source = "./modules/gateway"
  routes = { for key, e in module.environment : key => e.route }
}

module "environment" {
  source      = "./modules/environment"
  for_each    = local.environments
  team        = each.value.team
  application = each.value.application
  environment = each.value.environment
  size        = each.value.size
  entry       = each.value.entry
}

module "postgres" {
  source      = "./modules/postgres"
  for_each    = { for key, e in local.environments : key => e if length(e.databases) > 0 }
  application = each.value.application
  namespace   = module.environment[each.key].namespace
  databases   = each.value.databases
}

module "application" {
  source       = "./modules/application"
  for_each     = local.orders
  team         = each.value.team
  application  = each.value.application
  # A team has one configuration repository with a folder per application. Older orders name their own repository.
  config_repo  = try(each.value.config_repo, "${each.value.team}-config")
  folder       = can(each.value.config_repo) ? "" : each.value.application
  environments = each.value.environments
  depends_on   = [module.environment, module.postgres]
}
