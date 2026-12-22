# Phase 1 Data Model: Worktree DDEV Environments

**Date**: 2026-12-21 | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

This add-on has no database and no schema. Its "entities" are directories, generated files and
derived values. This document fixes what each one is, where it lives, who writes it and what makes
it valid, so that two commands never disagree about the same value.

---

## E-01 Main checkout

The repository's original working tree. It owns the shared Git directory.

| Field | Source |
| --- | --- |
| Path | `dirname` of `git rev-parse --git-common-dir`, resolved to an absolute path |
| Primary project name | `name:` in its `.ddev/config.yaml`, else its directory name with each underscore turned into a hyphen, as DDEV derives it. Never slugged: DDEV keeps the case, and the commands must reach the project under the name DDEV knows. |
| Database snapshots | `<path>/.ddev/db_snapshots` |

**Validation**: `git rev-parse --git-common-dir` must resolve, and the resulting directory must
exist. A main checkout that moved leaves every worktree's `.git` file dangling; the command fails
with a message that names the repair step (`spec.md` line 171).

**Why not `pwd`**: a setup hook runs in the new worktree, never in the main checkout
(`.ddev/scripts/worktree-lib.sh` lines 39 to 41).

---

## E-02 Worktree

A linked Git worktree. Distinguished from a main checkout by one test only:

```
git rev-parse --git-dir  !=  git rev-parse --git-common-dir
```

A linked worktree is the only case where the two differ
(`.ddev/scripts/guard-worktree.sh` line 25).

| Field | Source |
| --- | --- |
| Path | `git rev-parse --show-toplevel` |
| Branch | `git rev-parse --abbrev-ref HEAD` |
| Own Git metadata directory | `git rev-parse --git-dir` — inside the main checkout's `.git/worktrees/` |
| Provisioned | `.ddev/config.rd-worktree.local.yaml` exists and is ours (E-05) |

**State transitions**:

```
unprovisioned ──worktree-provision──► provisioned, running
provisioned   ──worktree-provision──► unchanged (idempotent, exit 0)
provisioned   ──worktree-refresh─► provisioned, new database, other volumes kept
provisioned   ──worktree-archive──► unprovisioned, checkout and branch intact
unprovisioned ──any ddev start──────► REFUSED by the guard (E-08)
```

The `unprovisioned → REFUSED` edge is the whole of US4. Without it a start claims the primary
project's hostnames.

---

## E-03 Source checkout

The checkout a worktree's startup takes settings and local files from when its own branch lacks
them: the checkout that ran `create`, else the main checkout
(`GLOSSARY.md`; Fire `lib.sh` lines 233 to 235).

**Why it exists**: a worktree on a branch that predates a setting would otherwise get the default
instead of the team's value (FR-024).

**Validation**: must be a directory, must not equal the worktree itself, and must hold
`.ddev/config.yaml`.

---

## E-04 Worktree environment

The DDEV project of one worktree: its name, hostnames, database, volumes and generated files.

| Field | Derivation | Rule |
| --- | --- | --- |
| **Name** | See E-04a | One derivation for the life of the worktree |
| Hostnames | Rewritten from the project's `additional_hostnames` against the base host | Each rendered label ≤ 63 characters |
| Compose project | `ddev-<name>` with dots removed, lowercased | — |
| Volumes | `docker volume ls --filter label=com.docker.compose.project=<compose project>`, plus `WORKTREE_EXTRA_VOLUMES` | — |
| Database source | E-07 | — |
| Status | `ddev describe <name>` | `running`, `stopped`, or absent |

### E-04a Name derivation

Ordered. The first rule that yields a non-empty value wins. **No later command re-derives**: rules 1
and 2 exist so that every command after the first reads the recorded name.

| # | Rule | Example |
| --- | --- | --- |
| 1 | `name:` in the worktree's own `.ddev/config.rd-worktree.local.yaml`, if that file is ours | `hassred-210` |
| 2 | `name:` in a legacy generated file (E-06) | `hassred-210` |
| 3 | First ticket key in the worktree directory name, lowercased | `HASSRED-210-widget-formulier` → `hassred-210` |
| 4 | First ticket key in the branch name, lowercased | `issue/HASSRED-210` → `hassred-210` |
| 5 | Slug of the worktree directory name | `my-spike` → `my-spike` |

**Ticket key pattern**: `[A-Z][A-Z0-9]+-[0-9]+`, case-insensitive, first match only.

**Validation**:

1. Non-empty. An empty result is a hard failure with the directory name in the message.
2. Every hostname the name renders has labels of 63 characters or fewer.
3. The name must not equal the primary project name, case ignored. Docker Compose and DNS ignore
   case, so `hasselt-2019-d11` and `HASSELT-2019-D11` share one Compose project and one hostname.
   Fire fails this explicitly (`lib.sh` lines 1471 to 1473) and the port keeps it.
4. No docker volume of the derived name may already exist, unless this worktree is already
   provisioned (FR-012).

**Why rule 3 beats rule 4**: two worktrees on one branch still get different names
(`worktree-lib.sh` line 68).

**Known limit**: two worktrees for one ticket derive the same name. Validation 4 turns that into a
refusal naming the leftover volume, not silent stale data. Recorded in research D-03.

---

## E-05 Generated worktree configuration

The add-on's own DDEV configuration fragment, and the marker that a worktree is provisioned.

| Property | Value |
| --- | --- |
| Path | `<worktree>/.ddev/config.rd-worktree.local.yaml` |
| Written by | `worktree-provision` |
| First line | `# Generated by ddev worktree-provision. Rerun that command instead of editing.` |
| Second line | `#ddev-silent-no-warn` |
| Committed | Never |

**Contents**: `override_config: true`, `name:`, the rewritten `additional_hostnames`,
`additional_fqdns: []`, and an empty string for each `host_*_port` the project sets.

**Why `override_config: true`**: these keys must *replace* the project's, never merge. A merged
hostname list would leave the worktree claiming the primary project's FQDNs. Every other key —
hooks, `web_environment`, `php_version` — keeps its `config.yaml` value, because this file does not
repeat it (`worktree-provision` lines 88 to 94).

**Why this file and not `config.local.yaml`**: `config.local.yaml` is a *user* file that
`WORKTREE_COPY_FILES` copies into a new worktree. Using it as the provisioned marker would mark
an unprovisioned worktree as provisioned. Research D-09.

**Why the name sorts as it does**: DDEV reads `config.*.yaml` in alphabetical order and the last
file wins. `config.rd-worktree.local.yaml` sorts after `config.local.yaml`, so a copied user file
cannot override the worktree's project name. `worktree-provision` fails the start when any
later-sorting `config.*.yaml` sets `name:`.

**Ownership test**: a command reads only the first line. A file at this path whose first line is not
the marker is a user file, and the command refuses to overwrite it (Constitution II).

---

## E-06 Legacy generated configuration

A file an earlier tool generated, holding a name this add-on must keep.

| Origin | Path | First-line marker |
| --- | --- | --- |
| Hasselt's `worktree-provision` | `<worktree>/.ddev/config.local.yaml` | `# Generated by 'ddev worktree-provision'. Not committed: this worktree runs` |

**Handling** (FR-043): read `name:` out of it, write E-05 with that name, then delete the legacy
file. Deleting it is correct because it is a generated file, not a user file, and leaving it would
let `WORKTREE_COPY_FILES` propagate its stale hostnames into the next worktree.

**Why keeping the name matters**: the worktree already has containers, volumes and hostnames under
it. A fresh derivation would make `worktree-archive` look for a project that does not exist and
leave the real volumes behind (`worktree-lib.sh` lines 61 to 66).

---

## E-07 Database source record

Where a worktree's database came from, and when.

| Property | Value |
| --- | --- |
| Path | Inside the worktree's own Git metadata directory (`git rev-parse --git-dir`) |
| Written by | `worktree-provision` and `worktree-refresh`, only when they create a database |
| Fields | `source`, `file`, `created` |

`source` is one of `primary`, `latest`, `fresh`, `snapshot`, `dump`, `unknown` (a worktree
provisioned before this record existed), or `none` (no database).

**Why it lives in the Git metadata directory**: Git deletes that directory with the worktree, so the
record cannot outlive what it describes.

**Read by**: `worktree-info`, which exposes it in both human and `--json` form (FR-037).

---

## E-08 Guard

Not a file the add-on generates in a worktree, but an installed file pair that runs before every
start.

| Property | Value |
| --- | --- |
| Installed files | `config.rd-worktrees.yaml` (a `hooks.pre-start` entry, no `override_config`) and `rd-worktrees/guard.sh` |
| Passes when | The checkout is not a linked worktree (E-02 test), **or** E-05 exists and is ours |
| Fails with | Exit 1 and a message naming `ddev worktree-provision` |

**Why a hook and not a command**: `ddev exec` and `ddev drush` start a project on demand, so the
collision happens without anyone typing `ddev start` (`guard-worktree.sh` lines 11 to 12).

**Open item**: DDEV's merge semantics for `hooks` across `config.*.yaml` are unverified. The
installed fragment must *add* its `pre-start` hook and keep the project's own hooks — Hasselt has
`post-start` hooks that create two databases. Research D-08 holds the fallback.

---

## E-09 Setting

One named value with a default. The only place project-specific knowledge lives (Constitution VI).

| Property | Value |
| --- | --- |
| Name | `WORKTREE_<NAME>` |
| Read from | `web_environment` in the checkout's `.ddev/config.yaml` and `.ddev/config.local.yaml` |
| Precedence, within one checkout | A later-sorting file wins, so `config.local.yaml` beats `config.yaml` |
| Precedence, across checkouts | The worktree's own files first; when none of them set it, the source checkout's (E-03) |
| Applies | Before the worktree's DDEV project exists — the commands parse the YAML directly, they do not ask DDEV |

An empty value counts as unset and falls through to the default. The full list is in
[contracts/settings.md](./contracts/settings.md).

---

## E-10 Seed artefact

The copy of the main checkout's database that provisioning creates.

| Property | Value |
| --- | --- |
| Path | `<main checkout>/.ddev/db_snapshots/rd-worktree-seed-<timestamp>-<type>_<version>.<ext>` |
| Created by | `worktree-provision` and `worktree-refresh`, with `--db=primary` |
| Retention | Only the newest `rd-worktree-seed-*` is kept |
| Deleted by | `worktree-archive` (FR-011) |

**Selection for `--db=latest`**: the newest `rd-worktree-seed-*` whose filename carries the
worktree's own database type and version; else the newest other snapshot that does, with a warning.
This is why a MySQL 8.4 worktree never restores a MariaDB snapshot.

**Why removal must delete it**: it lives in the *main* checkout, so it outlives the worktree, and
each one is a full copy of the database. Hasselt has two such files right now.

---

## E-11 Worktree registry

The list of environments `worktree-provision` has created, used to notice worktrees whose checkout
is gone.

| Property | Value |
| --- | --- |
| Location | DDEV's global directory |
| Entries | Project name and checkout path |
| Written under | A lock, so parallel starts do not corrupt it (FR-033) |

**Read by**: `worktree-list`, `worktree-prune`, and `worktree-provision`, which prints a
one-line notice when entries' checkouts are gone and never deletes them itself — a checkout on an
unmounted drive looks gone too.

---

## E-12 Start lock

| Property | Value |
| --- | --- |
| Location | DDEV's global directory, so every start shares it whatever its `TMPDIR` |
| Mechanism | A file created with `noclobber`, which opens with `O_EXCL` |
| Contents | The holder's pid and a token |

**Why not `mkdir`**: from Ubuntu 26.04 `mkdir` is uutils, which can succeed for each of several
parallel calls (Fire `lib.sh` lines 417 to 421).

**Why the token**: a command must release only a lock it holds, and subshells share their parent's
pid.

Satisfies FR-033 and SC-008.

---

## Relationships

```
Main checkout (E-01)
 ├── owns ──────────────► Shared Git directory ───► mounted into each worktree's web container
 ├── holds ─────────────► Seed artefact (E-10)
 └── 1..n linked ───────► Worktree (E-02)
                            ├── has 0..1 ─────────► Worktree environment (E-04)
                            │                         └── named by ───► E-04a
                            ├── marked by ────────► Generated configuration (E-05)
                            ├── migrated from ────► Legacy configuration (E-06)
                            ├── records ──────────► Database source (E-07)
                            └── guarded by ───────► Guard (E-08)

Source checkout (E-03) ──supplies──► Settings (E-09) and local files, when the worktree lacks them

DDEV global directory ──holds──► Registry (E-11) and Start lock (E-12)
```

## Invariants

1. One worktree has at most one environment, and that environment has exactly one name for its
   whole life.
2. No two DDEV projects claim one FQDN.
3. No command writes a committed project file.
4. No command deletes a Git branch (FR-032).
5. Removing an environment never touches the checkout; removing a checkout never happens inside
   this add-on.
6. A command refuses to overwrite a generated path it did not write.
