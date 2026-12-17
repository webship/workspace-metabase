<p align="center"><img src="https://raw.githubusercontent.com/webship/workspace-metabase/1.0.x/assets/logo.svg" alt="Metabase logo: this plugin supports Metabase" width="96"></p>

# @webship.co/workspace-metabase

<!-- links:start -->
**Links:** [npm](https://www.npmjs.com/package/@webship.co/workspace-metabase) · [GitHub](https://github.com/webship/workspace-metabase) · [Issues](https://github.com/webship/workspace-metabase/issues) · [Releases](https://github.com/webship/workspace-metabase/releases) · [Docs](https://webship.co/docs/webship-workspace/1.0.x/plugins/metabase) · [Webship Workspace](https://webship.co/docs/webship-workspace/1.0.x)
<!-- links:end -->

Metabase for the [Webship Workspace](https://github.com/webship/workspace) dashboard: a builder that runs Metabase
(business intelligence: questions, dashboards and collections over a database) from its open-source image, with the
project's PostgreSQL as its application database; the [step pack for Metabase](https://github.com/webship/metabase-steps)
wired into the testing setup of such a project; and its AI items (two agents, a skill, a command and two prompts for
building and testing Metabase projects), each listed in the workspace folder of its kind.

- **Metabase's open-source image from Docker Hub, by digest:**

  | Release | Image |
  | --- | --- |
  | 0.65.8 | `docker.io/metabase/metabase@sha256:6ae46d8f7719fd38098cdd79183ded16efe364a74b877dbccad4557396cb32a4` |

- **The project's PostgreSQL 17** (the core's own, db/db/db) is its application database (its users, questions,
  dashboards): the row's Backup and Restore dump and load it as for any project, and the
  [PostgreSQL plugin](https://github.com/webship/workspace-postgresql) adds its DATABASE menu. Never the app's built-in
  H2 file, which its makers advise against for any real use. The passwords of the databases it connects to are kept
  encrypted with a key made for the project (`MB_ENCRYPTION_SECRET_KEY`), and its sessions are signed with another
  (`MB_SESSION_SECRET_KEY`): without one, anyone who can read the database could forge a session.
- **No setup left open.** The app's first start opens a setup wizard to whoever comes first. With `--install` the plugin
  closes it at once through the app's own setup API, from this machine, making the admin `admin@example.com` with the
  password in `.webship-metabase/admin-password` (0600), read on the script's input, never on a command line; a build
  that cannot make it stops and says not to leave the project running.
- **A made-up sample database,** "Allotment Society" (6 members, 7 plots, 10 harvests, nothing real), written by the
  builder as a SQLite file (`.webship-metabase/sample/allotment.sqlite`) and connected, so a new project has something
  to ask. On DDEV that folder alone is given to the app, read-only. The app's own sample database and sample content
  are not loaded (`MB_LOAD_SAMPLE_CONTENT=false`).
- **Its memory held.** Metabase is a Java server: its heap is set (`-Xmx768m`), with its metaspace, code cache, thread
  stacks and threads, so it stays under its container's cap.
- **No request elsewhere.** Its anonymous tracking, update check, embedding and event collector are off
  (`MB_ANON_TRACKING_ENABLED=false`, `MB_CHECK_FOR_UPDATES=false`, `MB_ENABLE_EMBEDDING=false`,
  `MB_SNOWPLOW_AVAILABLE=false`), and the setup sets its tracking off once more in its own settings.
- **Every container capped** through the core's runtime layer: Metabase 1536 MB, PostgreSQL 384 MB, and DDEV's web
  container 512 MB on DDEV or the stack's mail catcher 128 MB elsewhere.
- **On DDEV,** Metabase runs as a service of the project (`.ddev/docker-compose.metabase.yaml`), and DDEV's nginx sends
  the project's address to it (the plugin's own `.ddev/nginx_full/nginx-site.conf`, with the scheme in
  `X-Forwarded-Proto`).
- **On Docker Compose, Podman and Kubernetes,** the image is the runtime layer's generic stack (its web container), and
  its own start (`/app/run_metabase.sh`, which runs the server itself when it is not root) is the server, as the stack's
  user. The app stops for good when its database goes away as it starts (Restore swaps the database under it), and the
  stack's web container is not started again by itself: the start is tried again, five times at most.

### A newer release

The builder pins one release, in one place: `METABASE_IMAGE` in `scripts/functions/fun-metabase.sh`. To take a newer
one: read its digest (`docker buildx imagetools inspect metabase/metabase:v<version>`), put it and its name there (and
in the step pack's demo), and run the proofs of the Runtimes table again. Take it from `metabase/metabase`, never
`metabase/metabase-enterprise`.

## Security

- **Its cookies.** The app keeps its session in cookies. Behind DDEV's TLS every one is flagged Secure: the app's
  address is https (`MB_SITE_URL`), and DDEV's nginx tells it the scheme the router saw (`X-Forwarded-Proto`). Seen on
  a DDEV project of this builder: `metabase.SESSION` Secure, HttpOnly, SameSite=Lax; `metabase.TIMEOUT` Secure, Lax
  (its page reads it); `metabase.DEVICE` Secure, HttpOnly, SameSite=None (it only marks a browser the app has seen, for
  its notice of a sign-in from a new device, and is no session). The first feature checks it: `Then the BI app's cookies
  should be safe for its scheme`.
- **Passwords** only in 0600 files of the project's folder, given to the plugin's script on its input. The script ends
  every API session it opens, and never prints a password or a session.

## Licence of the platform

Metabase's own code is AGPL-3.0 outside its `enterprise/` folder; the code in `enterprise/` is under a commercial
licence. The image `metabase/metabase` on Docker Hub is the open-source edition (AGPL-3.0); `metabase/metabase-enterprise`
is the commercial one. The plugin runs the open-source image only, unchanged, as a separate program: it pulls the image,
talks to the app over HTTP, carries none of its code, and is ISC.

## Install

```bash
cd ~/workspace
bash core/scripts/plugins.sh --require metabase --with-needs     # npm install into the dashboard
bash core/scripts/plugins.sh --activate metabase --with-needs    # plugins.metabase in settings.yml
bash core/scripts/plugins.sh --install metabase                  # the builder, functions, args, AI items
bash core/scripts/plugins.sh --configure metabase                # nothing to configure: it has no settings file
```

Or the same steps with the core's command line, from the workspace: `webship-workspace plugin require metabase --with-needs`, then `plugin activate`, `plugin install` (and `plugin configure`) with the same name.

The same four steps are buttons on the dashboard's **Settings → Plugins** page.

| What | Lands in |
| --- | --- |
| `cmd-metabase-project.sh` | every active sites folder: `dev/`, `test/`, `sandboxes/`, `demos/` |
| The agents `metabase-builder`, `metabase-tester` | `ai-agents/` |
| The skill `metabase-scenarios` | `ai-skills/` |
| The command `/metabase-test` | `ai-commands/` |
| The prompts `metabase-build-and-test`, `metabase-scenarios-for-a-project` | `ai-prompts/` |

## What it needs

A workspace starts empty, so the manifest says what else this plugin needs (`needs`):

- one sites folder, for the builder: `dev`, `test`, `sandboxes`, `demos` (`dev` is the one added when none is there).
- `ai-agents`, `ai-skills`, `ai-commands` and `ai-prompts`: the AI folders its items are placed in.
- Webship Workspace 1.0.60 or newer: the containers are capped through the core's runtime layer (`rt_memory`). An older
  workspace is told so before anything is made.
- Python 3 on this machine, for the plugin's script against the app's API and for writing the sample (its standard
  library only).
- About 2 GB of memory free for a project: Metabase is capped at 1536 MB and PostgreSQL at 384 MB.

Everything else Metabase does runs in its containers, through the container tool the workspace already needs.

## What the package holds

| Path | What it is |
| --- | --- |
| `commands/cmd-metabase-project.sh` | The builder, in the Build list as **Metabase (business intelligence)** |
| `scripts/functions/fun-metabase.sh` | The bash functions behind it; the names the core's tools look for (`set_metabase_users`, `add_metabase_users`, `cancel_metabase_users`, `testing_configure_metabase`, `metabase_is_project`) |
| `scripts/args/arg-metabase.sh` | Its argparse (`--runtime`, `--install`, `--launch`); the Build form draws the builder's flags from it |
| `scripts/metabase-admin.py` | Makes the admin through the setup API, connects the sample, makes or deactivates a user, through the app's API, its passwords on the input |
| `scripts/allotment.sql` | The sample's made-up data, written into the project's SQLite file |
| `testing/site.feature` | The first feature a project gets when testing is set up |
| `ai/` | The agents, the skill, the command and the prompts |
| `src/index.ts` | `register(api)`: what the assistant is told about Metabase here |
| `features/metabase.feature`, `features/metabase-runtimes.feature` | Scenarios for the dashboard's own browser suite |

## Users and roles

None yet: the plugin makes no test account today.

More roles: planned (`admin`, `analyst`).

Roles as Metabase documents them: https://www.metabase.com/docs/latest/people-and-groups/managing

## The commands

### Build and serve

```bash
cd ~/workspace/dev
bash cmd-metabase-project.sh reports --install                   # Metabase 0.65.8 with PostgreSQL 17, at https://reports.ddev.site
bash cmd-metabase-project.sh reports --install --runtime docker  # on Docker Compose (or podman, kubernetes)
bash cmd-metabase-project.sh reports --install --launch          # and open it in a browser
```

The builder deletes a project of the same name first. The project's folder holds `.webship-metabase/` (0700):
`metabase.env` (the app's settings, 0600), `encryption-key` and `session-key` (0600, made once), `admin-password` (0600), `metabase-admin.py`, and
`sample/allotment.sqlite`.

### Backup and restore

The application database is the project's PostgreSQL: the row's Backup archives the folder and dumps the database with
the core's own PostgreSQL dump; Restore loads it back. The sample is written again by every build.

### Test a project

```bash
bash cmd-tools-testing.sh reports          # webship-js, the step pack, the admin and the file of its password, a first feature
bash cmd-tools-testing.sh reports --run
```

The testing hook (`testing_configure_metabase`) adds `@webship-js/metabase-steps` to the project's `package.json`, its
step definitions to `cucumber.js` after webship-js's own, the project's address as the launch URL, the admin's e-mail
and the path of the project's password file (read at the run, never written into `cucumber.js`), and
`tests/features/site.feature`.

### Runtimes

| Runtime | The address | Proven with this builder |
| --- | --- | --- |
| DDEV (the default) | `https://<name>.ddev.site` | Yes: built from nothing with `--install` in 118 s (the admin made through the setup API, the sample connected); the step pack 7/7; the testing hook, its first feature 2/2 twice; every cookie Secure on https (the session HttpOnly and Lax); the viewer made and deactivated; a backup with the core's PostgreSQL dump; a stop (10.7 s) and start (92 s), the admin signing in after it. memory.peak: Metabase 1536 MiB of 1536 MiB (its page cache: 1283 MiB in use, no OOM), PostgreSQL 370 MiB of 384 MiB, DDEV's web 512 MiB of 512 MiB (no OOM) |
| Docker Compose (`--runtime docker`) | `http://127.0.0.1:<port>` | Yes: the admin made, the step pack 7/7, the viewer made and deactivated, a backup restored (the app started again once after the database was swapped, and the admin signs in), a stop (2.6 s); memory.peak: Metabase 1282 MiB of 1536 MiB, PostgreSQL 324 MiB of 384 MiB, the mail catcher 41 MiB of 128 MiB |
| Podman (`--runtime podman`) | `http://127.0.0.1:<port>` | Yes: the same; a stop in 3.0 s; memory.peak: Metabase 1183 MiB of 1536 MiB, PostgreSQL 347 MiB of 384 MiB, the mail catcher 38 MiB of 128 MiB |
| Kubernetes (`--runtime kubernetes`) | `http://<node address>:<NodePort>` | Yes (kind, its node capped at 3500 MB): the same, no error of the browser and none in the app's log; memory.peak: Metabase 1304 MiB of 1536 MiB, PostgreSQL 381 MiB of 384 MiB, the mail catcher 36 MiB of 128 MiB |

Each proof ran Metabase 0.65.8 on core 1.0.68 and the step pack's suite (the admin's session and its cookies, a wrong
password, a member's account, a SQL question saved and opened, rows counted, a collection, a dashboard and its card)
from this machine against the project's address, with no request outside it and no OOM kill (`journalctl -k`) in any.

Lando and Docksal are runtimes of the workspace too, not proven with this builder yet: it says so and stops, before
anything is made.

### Users

`cmd-tools-add-users.sh <name> metabase` makes the user `webship-viewer@example.com` (not an admin: it asks questions and
changes no setting); its password is in `.webship-metabase/webship-viewer-password` (0600, never shown).
`cmd-tools-cancel-users.sh <name> metabase` deactivates it (the app keeps a user's history and has no removal) and
removes its file. The step pack makes the users a scenario needs through the admin's dialog, and deactivates them.

## The AI items

| Item | Kind | What it is for |
| --- | --- | --- |
| `metabase-builder` | agent | Builds and keeps Metabase projects: their admin, sample, users, backups |
| `metabase-tester` | agent | Writes and runs scenarios with the step pack |
| `metabase-scenarios` | skill | The step pack's phrases, the rules that keep a suite green, three example features |
| `/metabase-test <project>` | command | Sets the pack up when missing, matches every step, runs, reports |
| `metabase-build-and-test` | prompt | Builds a Metabase project and proves it |
| `metabase-scenarios-for-a-project` | prompt | Writes and runs scenarios for its questions, dashboards and people |

Every item says the workspace is container-based (DDEV by default), and the agents and the skill send the reader to
the book *Automated Functional Testing Recipes* first.

```gherkin
Feature: The season's harvest on a dashboard

  Scenario: A saved question on a new dashboard
    Given I am signed in to the BI app as its admin
    When I ask the SQL question "select crop, sum(kg) as total from harvests group by crop" of the database "Allotment Society"
    Then the result should show 5 rows
    When I save the question as "Season harvest"
    And I create the dashboard "Season overview"
    And I add the question "Season harvest" to the dashboard "Season overview"
    Then the dashboard "Season overview" should show the card "Season harvest" with "Potatoes"
```

## Develop it

```bash
npm install
npm test        # builds, then the unit tests: the manifest, the scripts, the AI items, the needs
npm run lint    # the TypeScript compiler, no output
```

CI runs the same on Node.js 24 and 26, checks that every shell script parses, and runs the plugin's webship-js
features against a dashboard with the plugin installed (`featuresSite`:
`cmd-metabase-project.sh ci-metabase --install --runtime docker`).

## Sponsor

Webship-js, its step packs, Webship Workspace and its plugins are free and open source. If they help your team, please [sponsor Webship](https://webship.co/sponsor). Sponsorship keeps them working with every new release of the platforms they test.

## License

ISC (see `LICENSE`). The package carries no code of Metabase.

## Logo

The Metabase logo in this README comes from Simple Icons 16.37.0, filled with the colour the set lists for the brand;
the set is CC0-1.0. The Metabase name and logo are their owner's; this plugin is not affiliated with or endorsed by them.

## Languages

The strings this plugin draws are in `i18n/en.json`, written from the sources by the core's extractor, and translated in `i18n/ar.json`, which the manifest's `translations` ships. On a dashboard drawn in Arabic the plugin's menus, pages and settings labels are in Arabic; an older dashboard shows the English text.

After changing a text a person reads, run `WORKSPACE_APP=<core>/core/workspace-app npm run i18n` and add its translation to each catalog: `npm test` fails on a string that is not in the catalogs.
