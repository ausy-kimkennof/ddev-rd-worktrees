# Contract: Host commands

**Date**: 2026-12-21 | **Plan**: [../plan.md](../plan.md)

Seven DDEV host commands. Each is a file in `commands/host/`, each carries `#ddev-generated`, and
each accepts `--help` (FR-035).

DDEV dispatches a host command from the configuration on disk, so these commands need no registered
and no started project. A never-started worktree runs them (`worktree-provision` lines 14 to 16).

Every command prints the site URL, the project name it used, and the next command to run (FR-034).

---

## `ddev worktree-provision`

Give the current linked worktree its own DDEV project, hostnames and database, then start and build
it. **US1 (P1).** Replaces Hasselt's `ddev worktree-provision`.

```
Usage: ddev worktree-provision [--db=<source>] [--no-build] [--force]
```

| Flag | Meaning |
| --- | --- |
| `--db=<source>` | `primary`, `latest`, `fresh`, a snapshot file, or a SQL dump. Default: `WORKTREE_DB`. |
| `--no-build` | Skip `WORKTREE_BUILD_COMMAND` and print it instead. |
| `--force` | Rewrite the generated configuration for an already provisioned worktree. Never replaces a dependency tree, and never replaces an existing database. |

**Steps**, in order:

1. Refuse if this is the main checkout, naming `worktree-new` (FR-013).
2. Copy `WORKTREE_COPY_FILES` from the source checkout. First, because a copied
   `config.local.yaml` can change later settings.
3. Derive the name (data-model E-04a). Migrate a legacy generated file if one is present (E-06).
4. Validate the name: non-empty, every rendered hostname label ≤ 63 characters, not the primary
   project's name (FR-003).
5. Refuse if a docker volume of that name exists and this worktree is not already provisioned,
   naming the volume and the command that removes it (FR-012).
6. Exit 0 with "nothing to do" when already provisioned and `--force` is absent (FR-008).
7. Write the generated configuration (E-05) and the Git mount (E-05, `WORKTREE_MOUNT_GIT`).
8. Copy `WORKTREE_COPY_TREES` from the source checkout. Never overwrite; never change the
   source (FR-027). APFS clone, else plain copy, else warn and let the build rebuild (FR-028).
9. Take the start lock (FR-033). Seed a snapshot if the worktree has no database yet.
   `ddev start --seed-snapshot=<file>`. Release the lock.
10. Import a SQL dump if `--db` named one.
11. `ddev composer install` when the project has a `composer.json`.
12. Check the copy. On a copy with no tables, warn, skip the build, exit 0.
13. Run `WORKTREE_BUILD_COMMAND`, then `WORKTREE_POST_COPY_COMMAND`.

| Exit | When |
| --- | --- |
| 0 | Provisioned, or already provisioned, or the build failed with `WORKTREE_BUILD_FAILURE=warn` |
| 1 | Main checkout; name invalid; leftover volume; `ddev start` failed; build failed with `fail` |

**Must not prompt.** An agent tool calls it from a setup hook with no terminal (FR-031, SC-007).

---

## `ddev worktree-new`

Create the checkout for a branch and provision its environment. **US2 (P1).** Replaces Hasselt's
`ddev worktree-new`.

```
Usage: ddev worktree-new <branch|--pr=<number>> [base-ref] [--db=<source>] [--no-build]
```

**Steps**:

1. Refuse without a branch or a pull-request number.
2. Compute the target directory from `WORKTREE_DIR`. Refuse if it exists, **before** anything
   is created (FR-009 scenario 3).
3. Predict the name from the branch and run the same validation as `start` step 4 — **before**
   `git worktree add`, so a failure costs no checkout (FR-003).
4. `git worktree add <dir> <branch>` for an existing branch; `git worktree add -b <branch> <dir>
   <base-ref>` otherwise, with `base-ref` taken from the argument, else `WORKTREE_BASE_REF`.
5. `cd` into the new worktree and hand over to `worktree-provision`, passing `--db` and `--no-build`
   through.

`--pr=<number>` resolves the pull request's branch through the code host (US9, P3). Without access
it fails with a message naming the missing access (FR-039).

| Exit | When |
| --- | --- |
| 0 | Checkout created and provisioned |
| 1 | No branch; directory exists; name invalid; `git worktree add` failed; `start` failed |

---

## `ddev worktree-archive`

Delete this worktree's DDEV environment. **US3 (P1).** Replaces Hasselt's
`ddev worktree-archive`.

```
Usage: ddev worktree-archive [--keep-checkout] [--yes]
```

**Steps**:

1. Refuse if this is the main checkout, and delete nothing (FR-013).
2. Read the recorded name. Never re-derive (data-model E-04a rules 1 and 2).
3. `ddev delete --omit-snapshot --yes <name>`.
4. Delete every volume the Compose label finds, plus `WORKTREE_EXTRA_VOLUMES`.
5. Delete the seed artefact from the main checkout's `.ddev/db_snapshots` (FR-011).
6. Remove the entry from the registry.

**Never touches the checkout, the branch or the primary project.** `--keep-checkout` is the agent
tool's form: the tool deletes the checkout itself.

| Exit | When |
| --- | --- |
| 0 | Environment gone, **including** when the DDEV project was already deleted — it reports the missing project and removes leftover volumes (FR-010 scenario 3) |
| 1 | Main checkout |

**Must not prompt** (FR-031). An archive hook runs with no terminal. `--yes` is accepted and ignored,
so the agent-tool teardown line is identical to Fire's.

---

## `ddev worktree-refresh`

Replace this worktree's database with a new copy and run the build again, keeping its other volumes.
**US7 (P2).**

```
Usage: ddev worktree-refresh [--db=<source>] [--no-build] [--yes]
```

Refuses in a worktree that was never provisioned, naming `worktree-provision`. **Prompts** before
discarding the database; `--yes` skips the prompt for a caller with no terminal (FR-031).

Keeps the DDEV project and every volume but the database, so a search index survives — which
`ddev delete` would not.

---

## `ddev worktree-info`

One worktree's detail. **US6 (P2).**

```
Usage: ddev worktree-info [--json]
```

Human form: project name, status, URLs, database source and age, and the next command.

`--json` emits structured data for an agent (FR-037):

```json
{
  "name": "hassred-210",
  "status": "running",
  "urls": ["https://hassred-210.ddev.site", "https://alacarte.hassred-210.ddev.site"],
  "database": {"source": "primary", "file": "/path/to/.ddev/db_snapshots/rd-worktree-seed-20261221093000-mysql_8.4.zst", "created": "2026-12-21T09:30:05Z"}
}
```

`database.source` is one of `primary`, `latest`, `fresh`, `snapshot`, `dump`, `unknown` or `none`.

---

## `ddev worktree-list`

Every worktree of the repository, from any checkout. **US6 (P2).**

```
Usage: ddev worktree-list [--json]
```

One row per worktree: branch, DDEV project name, status, URL. Changes nothing.

---

## `ddev worktree-prune`

Find and delete the DDEV projects and volumes of worktrees whose checkout is gone. **US8 (P3).**

```
Usage: ddev worktree-prune [--yes]
```

Without `--yes` it **lists and deletes nothing**. With `--yes` it deletes. Listing and deletion are
separate steps (FR-038).

Keeps the environment of a worktree that merely moved. It never runs automatically: a checkout on an
unmounted drive looks gone too.

---

## Agent-tool integration

No code in the add-on. The tool calls the commands from its own hooks (`spec.md` line 285).

Hasselt's `orca.yaml`:

```yaml
version: 1
scripts:
  setup: ddev worktree-provision
  archive: ddev worktree-archive --keep-checkout --yes
```

A tool whose worktrees may sit on a branch older than the add-on needs the resolving form instead,
which finds the main checkout's copy through Git:

```sh
if [ -x .ddev/commands/host/worktree-provision ]; then ddev worktree-provision; else "$(dirname "$(git rev-parse --git-common-dir)")/.ddev/commands/host/worktree-provision"; fi
```

---

## Installation

`install.yaml` lists every file above, plus `rd-worktrees/lib.sh`, `rd-worktrees/guard.sh` and
`config.rd-worktrees.yaml`. `ddev_version_constraint` stays `>= v1.25.4`.

`post_install_actions` warns when the project already holds worktree commands of its own, naming
each file it finds (FR-042). Hasselt's seven files are the case this must catch:

```
.ddev/commands/host/worktree-new
.ddev/commands/host/worktree-provision
.ddev/commands/host/worktree-archive
.ddev/scripts/worktree-lib.sh
.ddev/scripts/guard-worktree.sh
.ddev/scripts/write-env-local.sh
.ddev/docker-compose.gitshared.yaml
```

The project commits the installed commands, because a new worktree holds only the files its branch
holds (FR-040).
