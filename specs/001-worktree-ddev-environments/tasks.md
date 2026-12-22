---

description: "Task list for Worktree DDEV Environments"
---

# Tasks: Worktree DDEV Environments

**Input**: Design documents from `specs/001-worktree-ddev-environments/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md),
[data-model.md](./data-model.md), [contracts/](./contracts/)

**Tests**: REQUIRED, not optional. Constitution Principle III states "Each new feature MUST add an
assertion to `health_checks()`. A feature with no assertion is not done." SC-009 repeats it.

**Organization**: grouped by user story, so each story ships and is tested on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel — a different file, and no dependency on an unfinished task
- **[Story]**: the user story the task serves (US1…US9)

## Path conventions

Paths are relative to the add-on repository root,
`/Users/kimkennof/Sites/__AUSY/ddev-rd-worktrees`. DDEV copies each `project_files` entry into a
consuming project's `.ddev/`, so `commands/host/worktree-provision` here becomes
`.ddev/commands/host/worktree-provision` there.

**One file dominates this feature.** `rd-worktrees/lib.sh` holds every shared function, so tasks
that touch it are sequential by definition and carry no `[P]`. That is the main limit on
parallelism; see the Parallel execution section.

---

## Phase 1: Setup

**Purpose**: clear the scaffold out of the way and set the add-on contract.

- [X] T001 [P] Delete the scaffold service file `docker-compose.rd-worktrees.yaml` and drop it from `project_files` in `install.yaml`, per research.md D-13
- [X] T002 [P] Create `NOTICE` at the repository root attributing the port to Four Kitchens (`fourkitchens/ddev-fire-worktrees`, Apache License 2.0), per research.md D-01
- [X] T003 Rewrite `install.yaml`: list the seven `commands/host/worktree-*` files, `rd-worktrees/lib.sh`, `rd-worktrees/guard.sh` and `config.rd-worktrees.yaml` under `project_files`; keep `ddev_version_constraint: '>= v1.25.4'`; correct the stale `fire-worktree-start` reference in its comment
- [X] T004 Add `post_install_actions` to `install.yaml` that warns for each pre-existing project worktree file it finds, naming all seven Hasselt paths listed in contracts/commands.md (FR-042)
- [X] T005 [P] Amend `.specify/memory/constitution.md`: the Add-On Constraints line naming `ddev/ddev-utilities:latest` as the default image is false once T001 lands. Bump the version and the Last Amended date per the Governance section

**Checkpoint**: `ddev add-on get` installs the add-on with no service container and no stale file.

---

## Phase 2: Foundational — BLOCKING

**Purpose**: port the shared library and build a test harness that can create a linked worktree.
Every user story depends on this phase. No command works until it is done.

**Source**: `fourkitchens/ddev-fire-worktrees` at `/Users/kimkennof/Downloads/ddev-fire-worktrees-main`.
Rename the `fw::` prefix to `rdw::` throughout. Keep Bash 3.2 compatibility: no `declare -A`, no
`mapfile`, no `readarray`, no `declare -n`, no `${var^^}`, no `jq`, no `yq`, no Python
(research.md D-01).

### Test harness first

- [X] T006 [P] Create `tests/worktree-helpers.bash` with a fixture that `git init`s the test project, makes one commit and runs `git worktree add`, so every story test has a real linked worktree
- [X] T007 Extend `setup()` in `tests/test.bats` to source `tests/worktree-helpers.bash`, and add bats tags per story so the P1 set can run alone

### The library

- [X] T008 Port the output, failure and ownership helpers into `rd-worktrees/lib.sh`: `rdw::die`, `rdw::warn`, `rdw::first_line`, `rdw::is_generated`, `rdw::wrote`, `rdw::refuse_overwrite`. The ownership test reads the **first line only** and compares it with the marker (data-model.md, E-05.Marker; FR-006)
- [X] T009 Port the checkout resolution into `rd-worktrees/lib.sh`: `rdw::context`, setting the worktree root, the main checkout and the shared Git directory. The main checkout is `dirname` of `git rev-parse --git-common-dir` resolved absolute, never `pwd` (data-model.md, E-01.Path). A linked worktree is the only case where `--git-dir` and `--git-common-dir` differ (data-model.md, E-02.Provisioned)
- [X] T010 Port the YAML readers into `rd-worktrees/lib.sh`: `rdw::yaml_scalar`, `rdw::yaml_nested`, `rdw::yaml_list`, `rdw::config_files`, `rdw::config_scalar`, `rdw::config_nested`, `rdw::config_list`, `rdw::web_environment`. No `yq`
- [X] T011 Implement `rdw::setting` and `rdw::source_checkout` in `rd-worktrees/lib.sh`, honouring the five-level precedence in data-model.md, E-09.Precedence: the worktree's own `config.local.yaml`, then its `config.yaml`, then the source checkout's two files, then the default. An empty value counts as unset (FR-022, FR-024)
- [X] T012 Implement the name derivation `rdw::worktree_name` in `rd-worktrees/lib.sh` with the five ordered rules of data-model.md, E-04a.Name. Rule 3 beats rule 4 so two worktrees on one branch still differ. The ticket-key match is `[A-Z][A-Z0-9]+-[0-9]+`, case-insensitive, first match only, and its `grep` MUST be followed by `|| true` because the callers run under `set -euo pipefail` (research.md D-03)
- [X] T013 Implement the four name validations in `rd-worktrees/lib.sh` per data-model.md, E-04a.Validation: non-empty, every rendered hostname label 63 characters or fewer, not equal to the primary project name, and no pre-existing docker volume of that name (FR-003, FR-012)
- [X] T014 Port `rdw::primary_name`, `rdw::project_name_of`, `rdw::tld`, `rdw::slug`, `rdw::check_hostname` and `rdw::urls` into `rd-worktrees/lib.sh`. `rdw::check_hostname` checks each DNS label of a rendered hostname against 63, not the bare name against a fixed cap (research.md D-10)
- [X] T015 Implement `rdw::rewrite_hostnames` in `rd-worktrees/lib.sh` taking the base host from `WORKTREE_BASE_HOST`, defaulting to the primary project name. `<sub>.<base host>` becomes `<sub>.<worktree name>`; any other host becomes `<host>.<worktree name>` (data-model.md, E-04.Hostnames; research.md D-05)
- [X] T016 Port the project and volume functions into `rd-worktrees/lib.sh`: `rdw::compose_project`, `rdw::project_volumes` (label `com.docker.compose.project`), `rdw::db_volume_exists`, `rdw::has_environment`, `rdw::status`, `rdw::delete_project`. `rdw::delete_project` also removes every name in `WORKTREE_EXTRA_VOLUMES` (research.md D-07)
- [X] T017 Port the start lock into `rd-worktrees/lib.sh`: `rdw::lock_token`, `rdw::try_lock`, `rdw::clear_stale_lock`, `rdw::release_lock`, `rdw::lock`, `rdw::unlock`. Use `noclobber`, never `mkdir` — from Ubuntu 26.04 `mkdir` is uutils and can succeed for several parallel callers (data-model.md, E-12.Mechanism; FR-033)
- [X] T018 Port the registry into `rd-worktrees/lib.sh`: `rdw::registry_file`, `rdw::with_registry_lock`, `rdw::registry_add`, `rdw::registry_remove`, `rdw::live_names`, `rdw::gone_entries`, `rdw::notice_gone_checkouts`. The file lives in DDEV's global directory (data-model.md, E-11)
- [X] T019 Port the database-source record into `rd-worktrees/lib.sh`: `rdw::db_record_file`, `rdw::record_db`, `rdw::db_source`, `rdw::db_created`. The record lives inside the worktree's own Git metadata directory, and `source` is one of `primary`, `latest`, `fresh`, `snapshot`, `dump`, `unknown`, `none` (data-model.md, E-07.source)
- [X] T020 Port the snapshot selection into `rd-worktrees/lib.sh`: `rdw::seed_snapshot`, `rdw::db_arg`, `rdw::is_dump`, `rdw::import_dump`. Name seeds `rd-worktree-seed-<timestamp>-<type>_<version>.<ext>`, keep only the newest, and filter candidates on the worktree's own database type and version (data-model.md, E-10.Retention; research.md D-12)
- [X] T021 Port the build helpers into `rd-worktrees/lib.sh`: `rdw::build_command`, `rdw::build_failure`, `rdw::is_drupal`, `rdw::check_copy`, `rdw::build_after_copy`, `rdw::build_failed`. Add `rdw::post_copy_command` for `WORKTREE_POST_COPY_COMMAND`, run after the build command (research.md D-11). Reject a `WORKTREE_BUILD_FAILURE` that is neither `fail` nor `warn`, naming both (contracts/settings.md, Validation)
- [X] T022 Port `rdw::copy_list`, `rdw::inside_project`, `rdw::copy_missing` and `rdw::copy_files` into `rd-worktrees/lib.sh` for `WORKTREE_COPY_FILES`. Warn and skip an entry whose path leaves the project (contracts/settings.md, Validation)
- [X] T023 Port `rdw::json`, `rdw::show_worktree`, `rdw::confirm`, `rdw::untracked` and `rdw::warn_untracked` into `rd-worktrees/lib.sh`
- [X] T024 Add a bats assertion to `health_checks()` in `tests/test.bats` that `rd-worktrees/lib.sh` is installed, sources cleanly and is Bash 3.2-safe (Constitution III)

**Checkpoint**: `rd-worktrees/lib.sh` sources without error and the worktree fixture builds. No
user-visible command yet.

---

## Phase 3: User Story 1 — Provision an existing worktree (P1)

**Goal**: one command gives a linked worktree its own DDEV project, hostnames and a copy of the main
database, and leaves the primary project untouched.

**Independent test**: create a worktree with `git worktree add`, run the command, open the site. The
main project still serves its own hostnames. Quickstart scenario 1.

- [X] T025 [US1] Implement `rdw::write_config` in `rd-worktrees/lib.sh`, writing `.ddev/config.rd-worktree.local.yaml` with the marker first line, `#ddev-silent-no-warn`, `override_config: true`, `name:`, the rewritten `additional_hostnames`, `additional_fqdns: []` and an empty string for each `host_*_port` the project pins (data-model.md, E-05; contracts/generated-files.md)
- [X] T026 [US1] Add the later-sorting guard to `rd-worktrees/lib.sh`: fail the run when any `config.*.yaml` that sorts after `config.rd-worktree.local.yaml` sets `name:`, naming the offending file (data-model.md, E-05)
- [X] T027 [US1] Implement the legacy migration in `rd-worktrees/lib.sh`: when `.ddev/config.local.yaml` carries Hasselt's generator header, read its `name:`, reuse it, then delete that file (data-model.md, E-06.marker; FR-043)
- [X] T028 [US1] Implement `rdw::copy_trees` in `rd-worktrees/lib.sh` for `WORKTREE_COPY_TREES`: skip a missing source, skip a destination that exists even under `--force`, try `cp -Rc`, and on failure `rm -rf` the destination **before** falling back to `cp -R` (research.md D-06; FR-026, FR-027, FR-028)
- [X] T029 [US1] Add the `/*` form to `rdw::copy_trees` in `rd-worktrees/lib.sh`: `web/libraries/*` copies each child that `git check-ignore` reports ignored in the source checkout, leaving tracked children alone (research.md D-06)
- [X] T030 [US1] Implement `rdw::start_worktree` and `rdw::start_steps` in `rd-worktrees/lib.sh`, in the thirteen-step order of contracts/commands.md
- [X] T031 [US1] Create `commands/host/worktree-provision` with the `#ddev-generated` marker, the DDEV `## Description`/`## Usage`/`## Flags` headers, `--db`, `--no-build`, `--force` and `--help` (FR-035)
- [X] T032 [US1] Make `worktree-provision` refuse in the main checkout and name `ddev worktree-new`, in `commands/host/worktree-provision` (FR-013)
- [X] T033 [US1] Make `worktree-provision` exit 0 with "nothing to do" when already provisioned and `--force` is absent, in `commands/host/worktree-provision`. An agent tool re-runs its setup hook and a non-zero exit fails its check (FR-008)
- [X] T034 [US1] Make `worktree-provision` print the site URL, the project name and the next command on success, in `commands/host/worktree-provision` (FR-034)
- [X] T035 [P] [US1] Add a bats test tagged `us1` to `tests/test.bats` for quickstart scenario 1: provision a fixture worktree, assert its own project name, assert its URL answers, assert the primary project is unchanged
- [X] T036 [P] [US1] Add a bats test tagged `us1` to `tests/test.bats` for quickstart scenario 2: a second run reports nothing to do and exits 0
- [X] T037 [P] [US1] Add a bats test tagged `us1` to `tests/test.bats` for quickstart scenario 4: a pre-existing docker volume of the derived name makes the command exit 1, naming the volume and the removal command
- [X] T038 [P] [US1] Add a bats test tagged `us1` to `tests/test.bats` asserting the command refuses in the main checkout
- [X] T039 [US1] Add a `health_checks()` assertion in `tests/test.bats` that `worktree-provision` is installed and `--help` succeeds (Constitution III)

**Checkpoint**: US1 ships on its own. A developer creates a worktree by hand and runs one command.

---

## Phase 4: User Story 4 — Refuse an unprovisioned worktree (P1)

**Goal**: a start in a worktree with no environment of its own stops and names the provision
command, so the primary project's hostnames are never claimed twice.

**Independent test**: create a worktree by hand, run `ddev drush status` in it, read the refusal.
Quickstart scenario 3.

**Why it follows US1 directly**: the guard's pass condition is the file US1 writes.

- [X] T040 [US4] **Spike, blocking**: verify how DDEV merges `hooks` across `config.*.yaml`. Write a throwaway project with a `pre-start` hook in `config.yaml` and another in an add-on-style `config.rd-worktrees.yaml` with no `override_config`, and record whether both run. Research.md D-08 holds the fallback if they do not
- [X] T041 [US4] Create `rd-worktrees/guard.sh` with the `#ddev-generated` marker. Exit 0 when the checkout is not a linked worktree, or when `.ddev/config.rd-worktree.local.yaml` exists and carries the add-on's marker (data-model.md, E-08; E-02.Provisioned). Otherwise exit 1 with a message naming `ddev worktree-provision`
- [X] T042 [US4] Create `config.rd-worktrees.yaml` holding **only** a `hooks.pre-start` entry that runs `rd-worktrees/guard.sh`, and **no** `override_config` key, so the project's own hooks survive (contracts/generated-files.md)
- [X] T043 [P] [US4] Add a bats test tagged `us4` to `tests/test.bats` for quickstart scenario 3: a project-starting command in an unprovisioned worktree exits 1 and names `ddev worktree-provision`, and the primary hostname is still claimed exactly once
- [X] T044 [P] [US4] Add a bats test tagged `us4` to `tests/test.bats` asserting the guard lets the main checkout start, and lets a provisioned worktree start
- [X] T045 [US4] Add a bats test tagged `us4` to `tests/test.bats` asserting that installing `config.rd-worktrees.yaml` **adds** its `pre-start` hook and **keeps** a `post-start` hook the project already declares. This is the regression test for T040
- [X] T046 [US4] Add a `health_checks()` assertion in `tests/test.bats` that `rd-worktrees/guard.sh` and `config.rd-worktrees.yaml` are installed (Constitution III)

**Checkpoint**: SC-006 holds. An unprovisioned worktree can no longer take the main site down.

---

## Phase 5: User Story 3 — Archive the environment, keep the checkout (P1)

**Goal**: one command deletes a worktree's DDEV project, database, service volumes and seed
artefact, and never touches the checkout, the branch or the primary project.

**Independent test**: provision a worktree, archive it, confirm no project and no volume of that
name remain while the checkout and branch stay. Quickstart scenario 5.

**Why it ships with US1**: without it every removed worktree leaks volumes silently, and the next
worktree of that name attaches stale data.

- [X] T047 [US3] Create `commands/host/worktree-archive` with the `#ddev-generated` marker, the DDEV headers, `--keep-checkout`, `--yes` and `--help`. `--yes` is accepted and ignored, so the agent-tool teardown line needs no change
- [X] T048 [US3] Make `worktree-archive` refuse in the main checkout and delete nothing, in `commands/host/worktree-archive` (FR-013)
- [X] T049 [US3] Make `worktree-archive` read the recorded name and never re-derive it, in `commands/host/worktree-archive` (data-model.md, E-04a rules 1 and 2). A second derivation drifts and then deletes nothing
- [X] T050 [US3] Implement the deletion sequence in `commands/host/worktree-archive`: `ddev delete --omit-snapshot --yes`, then every volume the Compose label finds plus `WORKTREE_EXTRA_VOLUMES`, then the seed artefact in the main checkout, then the registry entry (FR-010, FR-011)
- [X] T051 [US3] Make `worktree-archive` exit 0 when the DDEV project is already gone, reporting the missing project and still removing leftover volumes, in `commands/host/worktree-archive` (FR-010 scenario 3)
- [X] T052 [US3] Confirm `worktree-archive` never prompts, in `commands/host/worktree-archive`. An archive hook runs with no terminal (FR-031, SC-007)
- [X] T053 [US3] **Verify and close research.md D-07**: check whether `ddev-<name>-snapshots` carries the Compose label. If it does not, delete it as a named step in `commands/host/worktree-archive` rather than relying on `WORKTREE_EXTRA_VOLUMES`
- [X] T054 [P] [US3] Add a bats test tagged `us3` to `tests/test.bats` for quickstart scenario 5: after archiving, assert zero DDEV projects, zero volumes, zero seed artefacts, and that the checkout and the branch still exist (SC-005, FR-032)
- [X] T055 [P] [US3] Add a bats test tagged `us3` to `tests/test.bats` asserting a second archive run exits 0, and that the command refuses in the main checkout
- [X] T056 [US3] Add a `health_checks()` assertion in `tests/test.bats` that `worktree-archive` is installed and `--help` succeeds (Constitution III)

**Checkpoint**: the P1 floor is reached. US1 + US4 + US3 is a shippable, leak-free add-on.

---

## Phase 6: User Story 2 — Create a worktree and its environment in one command (P1)

**Goal**: one command creates the checkout for a branch and provisions its environment.

**Independent test**: run the command with a branch name in a main checkout and open the printed
site. Quickstart scenario 6.

- [X] T057 [US2] Create `commands/host/worktree-new` with the `#ddev-generated` marker, the DDEV headers, a branch argument, an optional base-ref argument, `--db`, `--no-build` and `--help`
- [X] T058 [US2] Implement the target directory from `WORKTREE_DIR` in `commands/host/worktree-new`, and refuse before changing anything when it exists (FR-009 scenario 3)
- [X] T059 [US2] Run the full name validation in `commands/host/worktree-new` **before** `git worktree add`, predicting the name from the branch, so a failure costs no checkout (data-model.md, E-04a.Validation; FR-003)
- [X] T060 [US2] Implement branch handling in `commands/host/worktree-new`: `git worktree add <dir> <branch>` for an existing branch, else `git worktree add -b <branch> <dir> <base-ref>` with the base-ref argument, else `WORKTREE_BASE_REF`, defaulting to the remote's default branch, else `main` (FR-009)
- [X] T061 [US2] Hand over from `commands/host/worktree-new` to `worktree-provision`, passing `--db` and `--no-build` through, and set the source checkout so the new worktree inherits settings and local files from the creating checkout (data-model.md, E-03)
- [X] T062 [P] [US2] Add a bats test tagged `us2` to `tests/test.bats` for quickstart scenario 6: create for a new branch, assert the branch, the checkout location and a running site
- [X] T063 [P] [US2] Add a bats test tagged `us2` to `tests/test.bats` asserting an existing target directory exits 1 and changes nothing, and that an over-long branch name exits 1 with **no** checkout created
- [X] T064 [US2] Add a `health_checks()` assertion in `tests/test.bats` that `worktree-new` is installed and `--help` succeeds (Constitution III)

**Checkpoint**: every P1 story is done. SC-001 holds.

---

## Phase 7: User Story 5 — Git inside the web container (P2)

**Goal**: Git commands work in the worktree's web container, with the access level a setting.

**Independent test**: provision a worktree, run a Git command in the web container, read the correct
branch and status. Quickstart scenario 7.

- [X] T065 [US5] Implement `rdw::mounts_git` in `rd-worktrees/lib.sh` as a three-way accessor for `WORKTREE_MOUNT_GIT`, taking `ro`, `rw` or `false`, defaulting to `ro`, and failing on any other value with all three named (contracts/settings.md, Validation; research.md D-04)
- [X] T066 [US5] Make `rdw::mounts_git` return off, whatever the setting says, when DDEV's global `no_bind_mounts` is true, in `rd-worktrees/lib.sh`
- [X] T067 [US5] Implement `rdw::write_git_mount` in `rd-worktrees/lib.sh`, writing `.ddev/docker-compose.rd-worktree-git.yaml` and `.ddev/rd-worktree-git`. The shared Git directory mounts at a fixed container path with `read_only` from the setting; the generated `.git` file mounts over the worktree's and is always read-only; both carry `create_host_path: false` (contracts/generated-files.md)
- [X] T068 [US5] Leave an unchanged `.ddev/rd-worktree-git` alone in `rd-worktrees/lib.sh`. A single-file bind mount pins the inode, so a running container only sees a change written in place
- [X] T069 [US5] Implement `rdw::remove_git_mount` and `rdw::check_git_mount` in `rd-worktrees/lib.sh`: delete both files on `false`, but only when the add-on wrote them, and refuse to overwrite either path otherwise (FR-006, FR-030)
- [ ] T070 [P] [US5] Add a bats test tagged `us5` to `tests/test.bats` for quickstart scenario 7: `ddev exec git status` in a provisioned worktree reports that worktree's branch, not the main checkout's
- [ ] T071 [P] [US5] Add a bats test tagged `us5` to `tests/test.bats` asserting `WORKTREE_MOUNT_GIT=false` removes both files and the project still starts, and that `ro` refuses a write from inside the container
- [ ] T072 [US5] Add a `health_checks()` assertion in `tests/test.bats` for the Git mount (Constitution III)
- [X] T073 [P] [US5] Document the three `.gitignore` lines a consuming project needs, in `README.md` (contracts/generated-files.md). The add-on cannot write `.gitignore`: it is a committed project file (FR-005)

---

## Phase 8: User Story 6 — See every worktree and its state (P2)

**Goal**: list every worktree with its branch, project, status and URL, and read one worktree's
detail in human and machine-readable form.

**Independent test**: provision two worktrees and run the list command from any checkout.
Quickstart scenario 10.

- [X] T074 [P] [US6] Create `commands/host/worktree-info` with the `#ddev-generated` marker, the DDEV headers, `--json` and `--help`
- [ ] T075 [US6] Emit the detail payload from `commands/host/worktree-info`: name, status, URLs, and a `database` object whose `source` is one of `primary`, `latest`, `fresh`, `snapshot`, `dump`, `unknown`, `none` (data-model.md, E-07.source; FR-037)
- [X] T076 [P] [US6] Create `commands/host/worktree-list` with the `#ddev-generated` marker, the DDEV headers, `--json` and `--help`, emitting one row per worktree with branch, project name, status and URL (FR-036)
- [ ] T077 [P] [US6] Add a bats test tagged `us6` to `tests/test.bats` for quickstart scenario 10: two provisioned worktrees both appear in the list, and `worktree-info --json` parses as JSON
- [ ] T078 [US6] Add `health_checks()` assertions in `tests/test.bats` that `worktree-info` and `worktree-list` are installed and `--help` succeeds (Constitution III)

---

## Phase 9: User Story 7 — Replace a stale database (P2)

**Goal**: one command replaces a worktree's database with a new copy and runs the build again,
keeping its other volumes.

**Independent test**: provision a worktree, change data in the main checkout, refresh, read the new
data. Quickstart scenario 9.

- [ ] T079 [US7] Implement `rdw::refresh_worktree` in `rd-worktrees/lib.sh`: drop and reseed the database as a first start would, keeping the DDEV project and every other volume, such as a search index (FR-018)
- [X] T080 [US7] Create `commands/host/worktree-refresh` with the `#ddev-generated` marker, the DDEV headers, `--db`, `--no-build`, `--yes` and `--help`
- [ ] T081 [US7] Make `worktree-refresh` refuse in a worktree that was never provisioned and name `ddev worktree-provision`, in `commands/host/worktree-refresh`
- [ ] T082 [US7] Make `worktree-refresh` prompt before discarding the database, and make `--yes` skip the prompt for a caller with no terminal, in `commands/host/worktree-refresh` (FR-031)
- [ ] T083 [P] [US7] Add a bats test tagged `us7` to `tests/test.bats` for quickstart scenario 9: after `--yes`, the database is a fresh copy and every non-database volume of that project still exists
- [ ] T084 [US7] Add a `health_checks()` assertion in `tests/test.bats` that `worktree-refresh` is installed and `--help` succeeds (Constitution III)

---

## Phase 10: User Story 8 — Clean up environments whose checkout is gone (P3)

**Goal**: find and delete the DDEV projects and volumes of removed worktrees, with listing and
deletion as separate steps.

**Independent test**: provision a worktree, delete its checkout with a plain Git command, run the
clean-up command. Quickstart scenario 11.

- [X] T085 [US8] Create `commands/host/worktree-prune` with the `#ddev-generated` marker, the DDEV headers, `--yes` and `--help`
- [ ] T086 [US8] Make `worktree-prune` list and delete nothing without `--yes`, in `commands/host/worktree-prune` (FR-038)
- [ ] T087 [US8] Make `worktree-prune` find environments through the registry **and** through Docker, so it also catches worktrees the registry never recorded, in `commands/host/worktree-prune` (data-model.md, E-11)
- [ ] T088 [US8] Make `worktree-prune` keep the environment of a worktree that merely moved, in `commands/host/worktree-prune`. A checkout on an unmounted drive looks gone too, so it never runs automatically
- [ ] T089 [P] [US8] Add a bats test tagged `us8` to `tests/test.bats` for quickstart scenario 11: a bare listing deletes nothing, and `--yes` removes the project and its volumes
- [ ] T090 [US8] Add a `health_checks()` assertion in `tests/test.bats` that `worktree-prune` is installed and `--help` succeeds (Constitution III)

---

## Phase 11: User Story 9 — Review a pull request in its own site (P3)

**Goal**: create a worktree from a pull request number and get a site running that code.

**Independent test**: run the create command with a pull request number and open the site.

- [ ] T091 [US9] Implement `rdw::pr_info` in `rd-worktrees/lib.sh`, resolving a pull request number to its branch through the code host
- [ ] T092 [US9] Add `--pr=<number>` to `commands/host/worktree-new`, failing with a message that names the missing access when the code host is unreachable (FR-039)
- [ ] T093 [P] [US9] Add a bats test tagged `us9` to `tests/test.bats` asserting that `--pr` without code-host access fails with the access named. A test with real access needs credentials CI does not hold

---

## Phase 12: Polish and cross-cutting concerns

### Documentation

- [X] T094 [P] Rewrite `README.md`: the command table for all seven commands, the settings table from contracts/settings.md, the `.gitignore` lines, and removal of the `RD_WORKTREES_DOCKER_IMAGE` row (Constitution, Add-On Constraints)
- [X] T095 [P] Create `docs/configuration.md` from contracts/settings.md, with the Hasselt example
- [X] T096 [P] Create `docs/databases.md` covering `--db=primary|latest|fresh|<snapshot>|<dump>` and when the database is copied
- [X] T097 [P] Create `docs/agent-tools.md` with the Orca setup and archive lines, and the resolving form for a branch older than the add-on (contracts/commands.md)
- [X] T098 [P] Create `docs/migrating.md` for a project replacing its own worktree commands, including what happens to worktrees those commands created (FR-043)
- [X] T099 [P] Extend `GLOSSARY.md` with the terms this feature adds, and keep every document's wording to the terms it defines (Constitution, Add-On Constraints)

### Spec and constitution corrections

- [X] T100 [P] Amend `specs/001-worktree-ddev-environments/spec.md` FR-021 to name `WORKTREE_BASE_HOST`, which SC-002 cannot hold without (research.md D-05)
- [X] T101 [P] Amend `specs/001-worktree-ddev-environments/spec.md` FR-021 to name the `/*` form of `WORKTREE_COPY_TREES` (research.md D-06)
- [X] T102 [P] Record the resolved FR-044, FR-045 and FR-046 decisions in `specs/001-worktree-ddev-environments/spec.md`, replacing the three `NEEDS CLARIFICATION` markers
- [X] T103 [P] Resolve `TODO(COMMAND_NAMES)`, `TODO(GIT_MOUNT_MODE)` and `TODO(RELEASE_POLICY)` in `.specify/memory/constitution.md`

### Cross-cutting verification

- [ ] T104 Add a bats test to `tests/test.bats` for quickstart scenario 8: two worktrees provisioned at the same time both end with a working site (SC-008, FR-033)
- [ ] T105 Add a bats test to `tests/test.bats` asserting the `cp -R` fallback path of `rdw::copy_trees`. CI has no macOS runner, so the APFS `cp -c` clone path is never exercised there (research.md D-14)
- [X] T106 Add a bats test to `tests/test.bats` asserting a project with **no** `WORKTREE_*` setting at all still gets a running worktree, which is Constitution VI's stated bar
- [ ] T107 Run `bats ./tests/test.bats --filter-tags '!release'` locally, then confirm all four CI combinations pass: `ubuntu-latest` and `ubuntu-24.04-arm` against DDEV `stable` and `HEAD` (Constitution, Development Workflow)
- [X] T108 Audit `rd-worktrees/lib.sh` and all seven commands against contracts/settings.md: no branch name, site alias, database name, dependency path, volume name or drush command may appear outside a default that works for a plain single-site project (Constitution VI)

### The Hasselt migration — proves SC-002 and SC-003

- [ ] T109 [US1] **Verify and close research.md D-11**: determine whether `ddev init-project` is safe to run against a restored database in HASSELT_2019_D11, and record the resulting `WORKTREE_BUILD_COMMAND` value in `docs/migrating.md`
- [ ] T110 Delete the seven project-local files in HASSELT_2019_D11 listed in contracts/commands.md, and remove the two `pre-start` hooks in its `.ddev/config.yaml` that called `guard-worktree.sh` and `write-env-local.sh`
- [ ] T111 Add the `WORKTREE_*` settings to HASSELT_2019_D11's `.ddev/config.yaml` per the example in contracts/settings.md, and leave `orca.yaml` unchanged
- [ ] T112 Run quickstart scenario 12 against HASSELT_2019_D11 end to end, including step 3 (all 47 subsite hostnames resolve as `<subsite>.<name>.ddev.site`), step 6 (a commit runs GrumPHP through the read-only mount) and step 8 (an existing worktree keeps its name and database)
- [ ] T113 Measure SC-004 on HASSELT_2019_D11: time `ddev worktree-new` against `ddev init` from an empty checkout, and record both numbers in `docs/migrating.md`
- [ ] T114 Prove SC-003: install the add-on in a second project of another type, such as Symfony, and provision a worktree there with no change to any file in `rd-worktrees/` or `commands/host/`. Record the project and its settings in `docs/migrating.md`

---

## Status at the end of the 2026-12-21 implementation run

**86 of 114 tasks done.** Phases 1 to 6 are complete and verified by a passing test suite: Setup,
Foundational, US1, US4, US3 and US2 — every P1 story.

Phases 7 to 11 (US5 to US9) have their command files and library functions in place from the port,
and they parse, but their behaviour is **not verified** against `contracts/commands.md`. The open
tasks in those phases are the verification and the tests, not the writing.

Not started: the Hasselt migration (T109 to T113) and the second-project proof (T114), which were
out of this run's agreed scope.

## Dependencies

### Phase order

```
Phase 1 Setup
   └─► Phase 2 Foundational ── BLOCKS EVERYTHING BELOW
          ├─► Phase 3  US1 (P1) ─┬─► Phase 4  US4 (P1)   needs US1's generated file
          │                      ├─► Phase 5  US3 (P1)   needs US1's name and volumes
          │                      ├─► Phase 6  US2 (P1)   calls US1
          │                      ├─► Phase 7  US5 (P2)
          │                      ├─► Phase 8  US6 (P2)
          │                      └─► Phase 9  US7 (P2)   needs US1's database handling
          ├─► Phase 10 US8 (P3)  needs the registry (T018) and US3's deletion (T050)
          └─► Phase 11 US9 (P3)  needs US2 (T057)
                 └─► Phase 12 Polish
```

### Story dependencies

| Story | Depends on | Why |
| --- | --- | --- |
| US1 | Foundational | Everything |
| US4 | US1 | Its pass condition is the file US1 writes |
| US3 | US1 | Reads the name US1 recorded; deleting a re-derived name deletes nothing |
| US2 | US1 | Calls `worktree-provision` for the environment |
| US5 | US1 | The mount is written during provisioning |
| US6 | US1 | Reads the name and the database record US1 writes |
| US7 | US1 | Repeats US1's database handling |
| US8 | US3, T018 | Repairs what US3 prevents, through the registry |
| US9 | US2 | A pull request is a branch for `worktree-new` |

### Blocking spikes

- **T040** blocks T042 and T045. If DDEV does not append hooks across `config.*.yaml`, US4 ships as
  documentation (a `pre-start` hook the project adds itself) rather than an installed file.
- **T053** may add a named step to T050.
- **T109** blocks T111.

---

## Parallel execution

`rd-worktrees/lib.sh` is one file, so Phase 2 is almost entirely sequential. The parallel work is in
tests, documentation and the per-command files.

**Phase 1** — T001, T002 and T005 together, then T003, then T004.

**Phase 2** — only T006 runs beside the library work. T008 through T023 are one file, in order.

**Phase 3** — after T034, run the four tests together:

```
T035  bats: provision a fixture worktree
T036  bats: rerun reports nothing to do
T037  bats: leftover volume refusal
T038  bats: refuses in the main checkout
```

**Phases 7 to 11** — the per-command files are independent of each other once Phase 3 is done:

```
T074  commands/host/worktree-info
T076  commands/host/worktree-list
T085  commands/host/worktree-prune
```

**Phase 12** — the whole documentation block runs at once:

```
T094 README.md        T095 docs/configuration.md   T096 docs/databases.md
T097 docs/agent-tools.md   T098 docs/migrating.md   T099 GLOSSARY.md
T100 T101 T102 spec.md      T103 constitution.md
```

T104 to T108 are sequential: they all run the same bats file against a shared Docker state.

---

## Implementation strategy

### MVP

**Phases 1, 2, 3 and 4 — US1 plus US4.** Provisioning without the guard is unsafe: a start in an
unprovisioned worktree claims the primary project's hostnames and the main site answers from the
wrong checkout. The two ship together or not at all.

### Increments

| Increment | Phases | Delivers |
| --- | --- | --- |
| 1 — MVP | 1, 2, 3, 4 | Provision a worktree by hand; the primary project is safe |
| 2 — P1 floor | 5 | Archive, so nothing leaks. **This is the first releasable version** |
| 3 | 6 | One-command create |
| 4 | 7, 8, 9 | Git in the container, inventory, refresh |
| 5 | 10, 11 | Prune, pull-request checkout |
| 6 | 12 | Documentation, the Hasselt migration, SC-002 to SC-004 |

Stop at increment 2 and the add-on is already better than Hasselt's scripts: same behaviour, no
project knowledge in the code. Everything after is Fire's extras.

### Rule for every increment

Constitution III: a feature with no `health_checks()` assertion is not done. T039, T046, T056, T064,
T072, T078, T084 and T090 are not optional polish.
