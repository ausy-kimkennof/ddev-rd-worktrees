# Implementation Plan: Worktree DDEV Environments

**Branch**: `main` (no branch hook is registered; `setup-plan.sh` reports `001-worktree-ddev-environments`)
| **Date**: 2026-12-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-worktree-ddev-environments/spec.md`

## Summary

Give each linked Git worktree of a company project its own DDEV project, database, hostnames and
working Git-in-container, through seven host commands and one shared Bash library.

The technical approach is a **port of `fourkitchens/ddev-fire-worktrees`** (Apache License 2.0, same
licence as this repository) with the `fw::` prefix renamed to `rdw::`, plus four additions that
Hasselt needs and Fire does not have: dependency-tree copying, a base-host setting for hostname
rewriting, a pre-start guard, and a ticket-key name rule. See [research.md](./research.md) for the
evidence behind each decision.

## Technical Context

**Language/Version**: Bash 3.2 — the macOS system shell. No `jq`, no `yq`, no Python, no
`declare -A`, no `mapfile`. Verified absent from Fire's `lib.sh` (research D-01).

**Primary Dependencies**: DDEV `>= v1.25.4` (`ddev start --seed-snapshot`, nested-project
deferral), `git` with worktree support, the `docker` CLI for volume listing and removal.

**Storage**: Plain files only. Per-worktree `.ddev/config.rd-worktree.local.yaml` and
`.ddev/docker-compose.rd-worktree-git.yaml` (generated, gitignored); a worktree registry and a start
lock under DDEV's global directory; a database-source record inside the worktree's own Git metadata
directory, so Git deletes it with the worktree.

**Testing**: `bats-core` with `bats-assert`, `bats-file` and `bats-support`, in `tests/test.bats`.

**Target Platform**: macOS and Linux hosts. Windows is out of scope for the first version
(`spec.md` line 280).

**Project Type**: DDEV add-on. Host commands plus one sourced library; no service container
(research D-13).

**Performance Goals**: SC-004 — provisioning a worktree must take less than a full dependency build
of the same project. On Hasselt that means copying about 1.6 GB of gitignored trees instead of
rebuilding them, and seeding the database from a physical snapshot rather than replaying SQL
(24 s snapshot, 67 s restore, measured at `worktree-provision` lines 75 to 76).

**Constraints**: No project-specific value in the add-on's code (Constitution VI). No committed
project file is changed (FR-005). Every rendered hostname label stays within 63 characters
(research D-10). Two DDEV projects never claim one FQDN (Constitution IV).

**Scale/Scope**: Seven host commands, one library of roughly 1700 lines, one guard script. The
reference project (Hasselt) carries 48 `additional_hostnames`, nine gitignored dependency trees and
three DDEV add-ons whose volumes must be reclaimed.

## Constitution Check

*GATE: checked before Phase 0, re-checked after Phase 1.*

Constitution version 2.0.0, ratified 2026-12-18.

| Principle | Verdict | Note |
| --- | --- | --- |
| I. Add-On Contract First | **PASS** | `install.yaml` lists every command, the library, the guard and the guard's config fragment. `ddev_version_constraint` stays `>= v1.25.4`, which research D-12 confirms is the floor `--seed-snapshot` needs. |
| II. Generated Files Stay Generated | **PASS** | Every installed file carries `#ddev-generated`. Every generated file names the command that writes it on its first line, and a command refuses to overwrite a generated path it did not write. The one comment-less format, the generated `.git` file, is marked by its path (research D-09). |
| III. Install Is Proven By Tests | **PASS, with a gap to close** | Each story adds an assertion to `health_checks()`. The gap: CI has no macOS runner, so the APFS `cp -c` path is never exercised. The fallback to `cp -R` is what the test asserts (research D-14). |
| IV. One Worktree, One Isolated DDEV Project | **PASS** | Per-label 63-character check on rendered hostnames, run before anything is created (research D-10). One derivation for the life of a worktree, through rule 1 of D-03. Removal is environment-then-checkout. |
| V. Scope Discipline | **PASS, with three flagged deltas** | Three settings are added that FR-021 does not enumerate: `WORKTREE_BASE_HOST` (D-05), the `/*` form of `WORKTREE_COPY_TREES` (D-06), and the three-valued `WORKTREE_MOUNT_GIT` (D-04, user-decided). Each is listed under Complexity Tracking with the reason. No user-facing string was chosen without a decision: FR-044, FR-045 and FR-046 all went to the user. |
| VI. Configuration, Not Project Knowledge | **PASS** | No branch name, site alias, database name, dependency path, volume name or drush command appears in the add-on. Every Hasselt value becomes an `WORKTREE_*` setting. The contract in `contracts/settings.md` is the audit surface. |

**Add-On Constraints**: one line of the constitution becomes false. It names
`ddev/ddev-utilities:latest` as the default image, and research D-13 removes the service container
that uses it. The constitution needs an amendment in the same change.

**Post-Phase-1 re-check**: unchanged. The design adds no further violation. `contracts/` makes the
Principle VI audit mechanical rather than a reading exercise.

## Project Structure

### Documentation (this feature)

```text
specs/001-worktree-ddev-environments/
├── spec.md               # Input
├── plan.md               # This file
├── research.md           # Phase 0 output
├── data-model.md         # Phase 1 output
├── quickstart.md         # Phase 1 output
├── contracts/
│   ├── commands.md       # The seven host commands: arguments, exit codes, output
│   ├── settings.md       # Every WORKTREE_* setting, its default and its reader
│   └── generated-files.md# Every file the add-on writes into a user checkout
├── checklists/
│   └── requirements.md   # Pre-existing
└── tasks.md              # Phase 2 output — NOT created by /speckit-plan
```

### Source Code (repository root)

```text
install.yaml                              # The add-on contract: project_files + post_install_actions
LICENSE                                   # Apache 2.0, unchanged
NOTICE                                    # NEW. Attributes the port to Four Kitchens (research D-01)
README.md                                 # Rewritten: command table, settings table, migration
GLOSSARY.md                               # Extended with the terms this plan introduces

commands/host/
├── worktree-provision                     # US1 (P1) — provision, idempotent
├── worktree-new                    # US2 (P1) — git worktree add, then start
├── worktree-archive                    # US3 (P1) — delete the environment, keep the checkout
├── worktree-refresh                   # US7 (P2) — replace the database, keep other volumes
├── worktree-info                      # US6 (P2) — one worktree, human or --json
├── worktree-list                      # US6 (P2) — every worktree of the repository
└── worktree-prune                     # US8 (P3) — environments whose checkout is gone

rd-worktrees/
├── lib.sh                                # The ported library. rdw:: prefix. Bash 3.2.
└── guard.sh                              # US4 (P1) — refuse a start in an unprovisioned worktree

config.rd-worktrees.yaml                  # Installed. hooks.pre-start only. No override_config.

docs/
├── configuration.md                      # Every setting
├── databases.md                          # --db sources
├── agent-tools.md                        # The Orca setup and archive lines
├── migrating.md                          # Replacing project-local worktree commands
└── agents/issue-tracker.md               # Pre-existing

tests/
├── test.bats                             # Extended: a Git repo with a linked worktree per story
└── testdata/                             # Pre-existing

# REMOVED
docker-compose.rd-worktrees.yaml          # The scaffold service (research D-13)
```

**Structure Decision**: a DDEV add-on has one fixed layout, set by `install.yaml`'s `project_files`
and by DDEV's own directory contract — host commands live in `commands/host/`, and anything else the
add-on ships lives in a directory of its own under `.ddev`. The source layout above is therefore not
a choice between options; it is the add-on contract. The one open choice is where the library lives,
and `rd-worktrees/lib.sh` mirrors Fire's `fire-worktrees/lib.sh` so that the port stays a readable
diff against its origin.

## Delivery order

The spec's priorities drive the order. Each row is independently shippable and independently
testable, as `spec.md` requires.

| Step | Stories | Deliverable |
| --- | --- | --- |
| 1 | Foundation | Port `lib.sh`, remove the scaffold service, add `NOTICE`, extend the bats harness with a linked-worktree fixture. No user-visible command yet. |
| 2 | US1, US4 | `worktree-provision` and the guard. Together they are the minimum that keeps the primary project safe. |
| 3 | US3 | `worktree-archive`. Ships with step 2 — FR-011 and SC-005 say an environment that cannot be removed leaks volumes silently. |
| 4 | US2 | `worktree-new`. |
| 5 | US5 | The Git mount, with `WORKTREE_MOUNT_GIT=ro\|rw\|false`. |
| 6 | US6, US7 | `worktree-info`, `worktree-list`, `worktree-refresh`. |
| 7 | US8, US9 | `worktree-prune`, and the pull-request argument to `create`. |
| 8 | SC-002 | Migrate Hasselt: delete its seven project-local files, set its settings, update `orca.yaml`. |

Steps 2 and 3 together are the P1 floor. Step 8 is the proof that Principle VI holds.

## Complexity Tracking

> Filled because the Constitution Check flags three scope deltas under Principle V.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| `WORKTREE_BASE_HOST`, a setting FR-021 does not enumerate | Hasselt sets no `name:` in `config.yaml`, so its primary project name is `hasselt-2019-d11` while its hostnames hang off `hasselt`. Fire's rule rewrites `alacarte.hasselt` to `alacarte.hasselt.<name>`, breaking all 47 subsite hostnames. SC-002 fails without it. | Inferring the base host from the first `additional_hostnames` entry is invisible magic that changes behaviour for any project listing an unrelated host first. Setting `name: hasselt` in Hasselt's committed `config.yaml` renames the primary project and orphans its volumes. |
| A `/*` form in `WORKTREE_COPY_TREES` | Hasselt's `.gitignore` ignores `/web/libraries/*` and un-ignores four tracked children. Copying the parent overwrites what Git checked out. | A second setting for "copy the ignored children of" doubles the configuration surface for one rule. A hardcoded `web/libraries` case violates Principle VI outright. |
| `WORKTREE_MOUNT_GIT` takes three values, not Fire's boolean | User decision of 2026-12-21. Read-only is the safe default, and `rw` is the escape hatch for the behaviour Hasselt has today, which read-only might break. | A boolean forces the project to choose between no Git in the container and the `git worktree prune` hazard, with nothing in between. |

## Phase status

- [x] Phase 0 — `research.md`. All three spec `NEEDS CLARIFICATION` markers resolved by user decision.
- [x] Phase 1 — `data-model.md`, `contracts/`, `quickstart.md`.
- [ ] Phase 2 — `tasks.md`, produced by `/speckit-tasks`.

Six open items are carried from Phase 0 into implementation. They are listed at the end of
`research.md`; three of them need a spec or constitution amendment rather than code.
