# platform-infrastructure

Orders for infrastructure and the Terraform modules that fulfil them. Owned by the platform team.

| I want to | Open |
|---|---|
| Check what to prepare | [Checklist before you order](docs/new-team-checklist.md) |
| Order infrastructure or change it | [New order](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=order.yml) |
| Add my team to the list | [Request a new team](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=new-team.yml) |

All forms: [New issue](https://github.com/Tests-before-POC/platform-infrastructure/issues/new/choose).

## How a team orders

1. [New issue](https://github.com/Tests-before-POC/platform-infrastructure/issues/new/choose) → **Order infrastructure**. Choose the team from the list and fill in the form. A team that is not on the list first sends **Request a new team**.
2. A bot opens a pull request with `orders/<team>/<application>.yaml`.
3. `check` tests the rules and builds the infrastructure on a trial cluster.
4. The platform team approves and merges.
5. `apply` checks the merged code again and moves the branch `approved`.
6. The agent in the target cluster notices the new commit within a minute and runs `terraform apply`.

GitHub has no access to the cluster: the agent pulls. That is why this repository can be public.

## What an environment contains

| Module | Creates |
|---|---|
| `environment` | Namespace, memory and pod limits, network closed by default, address in the gateway |
| `postgres` | Optional PostgreSQL: one database, user and random password per service |
| `application` | Argo CD project that limits the team to its own repository and namespaces |
| `gateway` | One shared entrance for all applications |

Every team has one configuration repository, `<team>-config`, with a folder for each application. Argo CD reads from it `chart/` and, for each application, `base/values.yaml`, `envs/<env>/values.yaml` and `envs/<env>/image.yaml`. An environment stays empty until the first promotion creates `image.yaml`. Older orders name their own repository in `config_repo`.

## Audit and failures

| Question | Answer |
|---|---|
| Who asked for it, who approved it | The issue, the pull request and its review. An approval is always given with **Review changes**, a merge alone leaves no approval |
| Which version ran when | History of `<application>/envs/<env>/image.yaml`, with the commit and the digest of the signed image |
| Who may release to PROD | First a reviewer of the `prod` environment in the code repository, without whom the image never reaches the PROD registry. Then the GitHub team `platform-owners`, who must approve the pull request in the configuration repository |
| Who may change the rules | Changes to `chart/`, the checks and `platform.json` also need `platform-owners`. Nobody can approve their own pull request. An administrator can skip an approval, and the history of the ruleset shows it |
| GitHub does not work | Running applications stay. Nothing new can be deployed until it is back |
| A version file is deleted by mistake | The running application stays, only updates stop |
| One application has a broken configuration | Other applications of the team can still be changed |
| The cluster is lost | Infrastructure and applications come back from Git. **Data and passwords do not**, there is no backup yet |

## Removing

Remove the environment from the order **and** add its name to `removals.txt`. Without that line the agent refuses, because the data would be lost.

## Agent

`kubectl apply -f agent/agent.yaml` installs it, `kubectl -n platform-system logs deploy/terraform-agent` shows what it did.
Every 10 minutes it also reverts changes made by hand. The Terraform state is a secret in `platform-system`, because it holds passwords.
