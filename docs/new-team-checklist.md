# Checklist: before you order infrastructure

Go through this list before you send the form. The example is team `team-c` with the application `notes`.

- [ ] You have write access to this repository. Without it the form does nothing.
- [ ] You have a name for **one** repository, the one with the code. The configuration repository belongs to the whole team and the platform prepares it.
- [ ] **Your team is on the list** in the [order form](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=order.yml). If not:
  1. Send [Request a new team](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=new-team.yml) with the name and purpose.
  2. The platform team approves and merges the pull request that appears.
  3. The name is on the list. Now you can order.
- [ ] You know what to enter in every field:

| Field | Example | Meaning |
|---|---|---|
| Team | `team-c` | Choose it from the list |
| Application name | `notes` | One short name, 3-20 small letters, digits or dashes, no spaces. It becomes the address, so no other team may use it |
| Environments | TEST, UAT | PROD can be added later |
| Size | `medium` | Limit for one environment. `small`: 1 GB and 5 pods, `medium`: 4 GB and 20 pods. With a Java service and a database choose `medium` |
| Code repository | `demo-notes-app` | The repository with the source code, only the name. It has to exist, but may still be empty |
| Service open to users | `web:8080` | The one service people open in the browser, and its port |
| Databases | `notes=notes-service` | Database = service that uses it, each in its own line. Empty when not needed |

- [ ] Ready? Open **[New order](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=order.yml)**.

# What happens next

| Step | Who | Where | Result |
|---|---|---|---|
| 1. Fill in the form | Team | [New order](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=order.yml) | A pull request appears by itself |
| 2. Approve | Platform | [Pull requests](https://github.com/Tests-before-POC/platform-infrastructure/pulls) | TEST and UAT exist, still empty |
| 3. Prepare the application | Team | Your computer | Code that follows the standard |
| 4. Prepare the repositories | Platform | `platform-service-template` | The code repository has a pipeline, `team-c-config` has a folder `notes` |
| 5. Send the code | Team | The new code repository | The application runs on TEST |

## 1. Fill in the form [Team]

- [ ] Fill in [New order](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=order.yml) with the values from the checklist.
- [ ] Click **Create**. After about a minute a comment appears under the order:
  - a link to a pull request: the form is correct, go on
  - "Not ready yet": the title changes to `Order: needs correction`. Edit the same order and correct the listed fields

## 2. Approve [Platform]

- [ ] Open the pull request from the comment and wait until `gate` is green, about 3 minutes.
- [ ] **Files changed**: is this the right team, application and size?
- [ ] **Review changes → Approve → Submit review**, then **Squash and merge** in the **Conversation** tab.
- [ ] After about 5 minutes open `http://notes-test.localhost:8090` on the computer with the cluster. **Error 502 is the correct result here**: the place is ready and waits for the application. Error 404 means it is not ready yet.

## 3. Prepare the application [Team]

You can do this while the order waits for approval.

- [ ] Every service follows the standard:
  - [ ] listens on port 8080
  - [ ] answers on a health address (Java: `/actuator/health/liveness` and `/actuator/health/readiness`)
  - [ ] runs as user 65532, never as root
  - [ ] writes files only to `/tmp`
  - [ ] has its own folder with a `Dockerfile`
  - [ ] has automatic tests: `mvn verify` that creates `target/app.jar`, or `node --test`
- [ ] A service with a database reads the address from `DB_HOST` and the password from `DB_PASSWORD`. The user name is the same as the database name. Never write a password in the code or in Git.
- [ ] Describe the services for the platform team, using [`notes.json`](https://github.com/Tests-before-POC/platform-service-template/blob/main/applications/notes.json) as the example.

## 4. Prepare the repositories [Platform]

- [ ] In your local folder `platform-service-template` create `applications/notes.json` from the description you got in step 3:

  ```json
  {
    "team": "team-c",
    "application": "notes",
    "repository": "demo-notes-app",
    "images": "notes-container",
    "services": [
      { "name": "web", "path": "web", "type": "node", "memory": "128Mi", "live": "/healthz", "ready": "/healthz",
        "env": { "NOTES_URL": "http://notes-service:8080" } },
      { "name": "notes-service", "path": "notes-service", "type": "java", "database": "notes" }
    ]
  }
  ```
- [ ] The first application of the team only: `python create.py team-c --publish` creates `team-c-config`. Give the `tbp-promoter-01` app access to it.
- [ ] `python create.py applications/notes.json --publish` fills the empty code repository (pipeline, Dependabot, branch rules) and opens a pull request with the folder `notes` in `team-c-config`. Another member of `platform-owners` approves it, then merge it.
- [ ] Send `applications/notes.json` to `platform-service-template` through a pull request.
- [ ] Store the key of the app as the secret `PROMOTER_PRIVATE_KEY` in `demo-notes-app`.
- [ ] Give the team write access to both repositories.

## 5. Send the code [Team]

- [ ] Put the code on a branch `feature/NOTES-1-first-version` and open a pull request to `develop`. The title needs a work item key, for example `NOTES-1 First version`.
- [ ] Wait for `ci / gate`. The run page shows the result of every test. A serious CodeQL finding or a new library with a serious vulnerability blocks the merge.
- [ ] Merge. The pipeline builds and signs the images.
- [ ] The first time only: the new images are private, so `check / validate` in `team-c-config` fails. Make every `notes-container-dev/...` package public (organisation → **Packages** → package → **Package settings → Change visibility**), then run the failed check again.
- [ ] Open `http://notes-test.localhost:8090`. The new version appears up to 3 minutes after the pull request in `team-c-config` merges itself.

## Later: UAT and PROD [Team]

- [ ] UAT: create the branch `release/1.0` from `develop`. Merge the pull request that appears in `team-c-config`. The first time make the `notes-container-staging/...` packages public.
- [ ] PROD, only if it was ordered: merge `release/1.0` into `main` with a **merge commit**, add the tag `v1.0.0`, approve the `prod` environment. Then a member of `platform-owners` approves the pull request in `team-c-config`, and you merge it. The first time make the `notes-container-prod/...` packages public.

## When something does not work

| What you see | What to do |
|---|---|
| My team is not on the list | Send [Request a new team](https://github.com/Tests-before-POC/platform-infrastructure/issues/new?template=new-team.yml) and wait for the merge |
| No comment under the form after a few minutes | The author needs write access. See the `order` run in **Actions** |
| "Not ready yet" under the order | Correct the listed fields by editing the issue |
| Error 502 | The environment has no application yet, or the service does not listen on 8080 |
| Error 404 | This address was not ordered |
| `MANIFEST_UNKNOWN` or `denied` in a check | The image is still private, see step 5 |
| `chart/ differs from the platform standard` | Restore `chart/` from `platform-workflows`. Settings belong to `base/` and `envs/` |
| Pods are missing although the version is new | The limit is used up. Order a bigger size with a new order for the same application |

Need another environment or a bigger size later? Send the form again with the same team and application name and the **complete** list of environments and databases. Whatever is missing from the form counts as removed. The platform refuses to delete an environment until it is also named in [`removals.txt`](../removals.txt).
