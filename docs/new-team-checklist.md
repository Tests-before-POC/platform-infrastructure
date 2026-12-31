# Checklist for a new team

From nothing to an application running on TEST. The example is team `team-c` with the application `notes`.
**[Team]** is your step, **[Platform]** is done by the platform team at your request.

## 1. Before you order

- [ ] **[Team]** Agree on these values. They are used in several places and have to be the same everywhere.

  | Value | Example | Rule |
  |---|---|---|
  | Team | `team-c` | `team-` and up to 10 small letters or digits |
  | Application name | `notes` | 3-20 characters: small letters, digits, dashes |
  | Code repository | `demo-notes-app` | does not exist yet |
  | Configuration repository | `demo-notes-config` | does not exist yet |
  | Service open to users | `web:8080` | one service, the only entrance from outside |
  | Databases | `notes=notes-service` | database = service that uses it, up to 5 |

- [ ] **[Team]** Choose the size. Add up the memory of all pods, 256 MB for PostgreSQL, and the biggest pod once more, because a new version starts before the old one stops.

  | Size | Limit for one environment |
  |---|---|
  | `small` | 1 GB, 5 pods |
  | `medium` | 4 GB, 20 pods |

  Example: `web` 128 MB + `notes-service` 384 MB + PostgreSQL 256 MB + 384 MB for the update = 1152 MB, so `medium`.

- [ ] **[Platform]** Add the team to the list in [`order.yml`](../.github/ISSUE_TEMPLATE/order.yml) and give its members write access to this repository.

## 2. Order the infrastructure

- [ ] **[Team]** Fill in [Order infrastructure](https://github.com/Tests-before-POC/platform-infrastructure/issues/new/choose). Write every database in its own line.
- [ ] **[Team]** Read the comment under your issue. Either it lists what to correct (edit the issue, do not open a new one), or it links to a pull request.
- [ ] **[Platform]** Check the pull request: the `gate` check is green and the file in `orders/` is what the team needs. Then **Files changed → Review changes → Approve**, and merge.
- [ ] **[Platform]** About 5 minutes later confirm that the environments exist: `bash platform.sh status` on the computer with the cluster.

`http://notes-test.localhost:8090` now answers with error 502. That is correct: the place is ready, the application is not there yet.

## 3. Prepare the application

You can do this while the order is waiting.

- [ ] **[Team]** Every service follows the standard:
  - [ ] listens on port 8080
  - [ ] answers on a health address (Java: `/actuator/health/liveness` and `/actuator/health/readiness`)
  - [ ] runs as user 65532, never as root
  - [ ] writes files only to `/tmp`
  - [ ] has its own folder with a `Dockerfile`
  - [ ] has automatic tests: `mvn verify` that creates `target/app.jar`, or `node --test`
- [ ] **[Team]** A service with a database reads the address from `DB_HOST` and the password from `DB_PASSWORD`. The user name is the same as the database name. Never write a password in the code or in Git.
- [ ] **[Team]** Describe the services for the platform team, using [`ideas.json`](https://github.com/Tests-before-POC/platform-service-template/blob/main/applications/ideas.json) as the example.

## 4. Create the repositories

- [ ] **[Platform]** Add the description as `applications/notes.json` in [`platform-service-template`](https://github.com/Tests-before-POC/platform-service-template) and run `python create.py applications/notes.json --publish`. It creates both repositories with the pipeline, Dependabot and branch rules. The first `ci` run is red, because there is no code yet.
- [ ] **[Platform]** Give the `tbp-promoter-01` app access to `demo-notes-config`.
- [ ] **[Platform]** Store the key of that app as the secret `PROMOTER_PRIVATE_KEY` in `demo-notes-app`.
- [ ] **[Platform]** Give the team write access to both repositories.

## 5. First version on TEST

- [ ] **[Team]** Put the code on a branch `feature/NOTES-1-first-version` and open a pull request to `develop`. The title needs a work item key, for example `NOTES-1 First version`.
- [ ] **[Team]** Wait for `ci / gate`. The run page shows the result of every test. A serious CodeQL finding or a new library with a serious vulnerability blocks the merge.
- [ ] **[Team]** Merge. The pipeline builds and signs the images.
- [ ] **[Team]** The first time only: the new images are private, so `check / validate` in `demo-notes-config` fails. Make every `notes-container-dev/...` package public (organisation → **Packages** → package → **Package settings → Change visibility**), then run the failed check again.
- [ ] **[Team]** Open `http://notes-test.localhost:8090`. The new version appears up to 3 minutes after the pull request in `demo-notes-config` merges itself.

## 6. UAT and PROD

- [ ] **[Team]** UAT: create the branch `release/1.0` from `develop`. Merge the pull request that appears in `demo-notes-config`. The first time make the `notes-container-staging/...` packages public.
- [ ] **[Team]** PROD, only if it was ordered: merge `release/1.0` into `main` with a **merge commit**, add the tag `v1.0.0`, approve the `prod` environment and merge the pull request in `demo-notes-config`. The first time make the `notes-container-prod/...` packages public.

## When something does not work

| What you see | What to do |
|---|---|
| No comment under the order after a few minutes | The title has to start with `Order` and the author needs write access. See the `order` run in **Actions** |
| "Not ready yet" under the order | Correct the listed fields by editing the issue |
| Error 502 | The environment has no application yet, or the service does not listen on 8080 |
| Error 404 | This address was not ordered |
| `MANIFEST_UNKNOWN` or `denied` in a check | The image is still private, see step 5 |
| `chart/ differs from the platform standard` | Restore `chart/` from `platform-workflows`. Settings belong to `base/` and `envs/` |
| Pods are missing although the version is new | The limit is used up. Order a bigger size with a new order for the same application |

Need another environment or a bigger size later? Send the form again with the same team and application name and the **complete** list of environments and databases. Whatever is missing from the form counts as removed. The platform refuses to delete an environment until it is also named in [`removals.txt`](../removals.txt).
