# Quickstart: validating Worktree DDEV Environments

**Date**: 2026-12-21 | **Plan**: [plan.md](./plan.md)

Runnable scenarios that prove the feature works end to end. Each one maps to a user story and to the
success criteria it proves. Run them in order: scenario 1 is the precondition for most of the rest.

## Prerequisites

| Requirement | Check |
| --- | --- |
| DDEV `>= v1.25.4` | `ddev --version` |
| Docker running | `docker info` |
| `bats-core`, `bats-assert`, `bats-file`, `bats-support` | `brew install bats-core` plus the libraries |
| A Git repository with a DDEV project | Any project, or the bats fixture |

The add-on's own tests build their fixture. These scenarios are the manual equivalent, for a real
project.

```bash
cd <main checkout>
ddev add-on get ausy-kimkennof/ddev-rd-worktrees
git add .ddev && git commit -m "Add the worktree add-on"
ddev restart
```

The commit is required. A new worktree holds only the files its branch holds (FR-040).

---

## Scenario 1 — Provision an existing worktree

**Story**: US1 (P1). **Proves**: SC-001, FR-007, FR-015.

```bash
cd <main checkout>
ddev start                                   # the snapshot needs a running database
git worktree add ~/Worktrees/demo/ABC-123-demo -b issue/ABC-123
cd ~/Worktrees/demo/ABC-123-demo
ddev worktree-provision
```

**Expected**:

- The command prints the derived project name, the site URL and the next command.
- The site answers on its own hostname. The main project still answers on its own.
- The worktree's database holds a copy of the main checkout's data.

**Verify**:

```bash
ddev describe | head -5                      # the worktree's own project name
curl -sI "https://$(ddev describe -j | grep -o '"name":"[^"]*"' | head -1)" | head -1
cd <main checkout> && ddev describe | head -5   # unchanged
```

---

## Scenario 2 — Rerunning provisioning changes nothing

**Story**: US1 scenario 2. **Proves**: FR-008, SC-007.

```bash
cd ~/Worktrees/demo/ABC-123-demo
ddev worktree-provision
echo "exit=$?"
```

**Expected**: a message that nothing is to do, and `exit=0`. An agent tool re-runs its setup hook,
and a non-zero exit there fails the tool's check.

---

## Scenario 3 — The guard refuses an unprovisioned worktree

**Story**: US4 (P1). **Proves**: SC-006, FR-014.

```bash
git worktree add ~/Worktrees/demo/ABC-999-guard -b issue/ABC-999
cd ~/Worktrees/demo/ABC-999-guard
ddev drush status                            # starts the project on demand
echo "exit=$?"
```

**Expected**: `exit=1`, and a message naming `ddev worktree-provision`. **Nothing starts.**

**Verify the main site is untouched** — this is the failure the guard exists for:

```bash
ddev list | grep -c "<main checkout hostname>"   # exactly 1
```

Use `ddev drush status`, not `ddev start`. The point of the guard is that `ddev exec` and
`ddev drush` start a project on demand, so the collision happens without anyone typing `ddev start`.

---

## Scenario 4 — Provisioning refuses to attach stale data

**Story**: US1 scenario 4. **Proves**: FR-012.

```bash
cd ~/Worktrees/demo/ABC-123-demo
NAME=$(ddev worktree-info --json | grep -o '"name":"[^"]*"' | cut -d'"' -f4)
cd ~ && git worktree remove ~/Worktrees/demo/ABC-123-demo --force   # no archive step
docker volume ls | grep "$NAME"              # the volumes are still there

git worktree add ~/Worktrees/demo/ABC-123-demo -b issue/ABC-123-again
cd ~/Worktrees/demo/ABC-123-demo
ddev worktree-provision
echo "exit=$?"
```

**Expected**: `exit=1`, the leftover volume named, and the command that removes it named. The
worktree must **not** come up on a stale database.

---

## Scenario 5 — Archive leaves no volumes and keeps the checkout

**Story**: US3 (P1). **Proves**: SC-005, FR-010, FR-011, FR-032.

```bash
cd ~/Worktrees/demo/ABC-123-demo
NAME=$(ddev worktree-info --json | grep -o '"name":"[^"]*"' | cut -d'"' -f4)
ddev worktree-archive
```

**Verify**:

```bash
ddev list | grep -c "$NAME"                              # 0
docker volume ls -q | grep -c "$NAME"                    # 0
ls -d ~/Worktrees/demo/ABC-123-demo                      # still there
git -C ~/Worktrees/demo/ABC-123-demo branch --show-current   # still there
ls <main checkout>/.ddev/db_snapshots | grep -c rd-worktree-seed   # the seed artefact is gone
```

The last line is FR-011. A seed artefact left in the main checkout is a full copy of the database.

Run it a second time: it must report the missing project, remove any leftover volume and exit 0.

---

## Scenario 6 — Create a worktree and its environment in one command

**Story**: US2 (P1). **Proves**: SC-001, FR-009.

```bash
cd <main checkout>
ddev worktree-new issue/ABC-456
```

**Expected**: the branch is created from `WORKTREE_BASE_REF`, the checkout appears under
`WORKTREE_DIR`, the environment is provisioned, and the command prints the URL.

**Then prove it stops before it changes anything** (FR-009 scenario 3):

```bash
ddev worktree-new issue/ABC-456
echo "exit=$?"                               # 1, and the directory is untouched
```

**And that the length check runs first** (FR-003):

```bash
ddev worktree-new issue/a-branch-name-long-enough-to-overflow-a-dns-label-when-the-project-adds-its-own-prefix-to-it
echo "exit=$?"                               # 1, and NO checkout was created
ls ~/Worktrees/demo/ | grep -c overflow      # 0
```

---

## Scenario 7 — Git works inside the web container

**Story**: US5 (P2). **Proves**: FR-029, FR-030.

```bash
cd ~/Worktrees/demo/ABC-456
ddev exec git status
ddev exec git rev-parse --abbrev-ref HEAD    # issue/ABC-456
```

**Expected**: the worktree's own branch and status, not the main checkout's.

**Then prove the setting turns it off**:

Add `- WORKTREE_MOUNT_GIT=false` under `web_environment` in `.ddev/config.local.yaml`, then:

```bash
ddev worktree-provision --force
ddev exec git status                         # fails; the container has no Git metadata
ddev describe | head -3                      # but the project still runs
```

**Read-only is the default.** A write from inside the container is expected to fail:

```bash
ddev exec git commit --allow-empty -m test   # fails under WORKTREE_MOUNT_GIT=ro
```

Set `WORKTREE_MOUNT_GIT=rw` only if a real workflow needs it. Research D-04 records the hazard: a
`git worktree prune` inside the container deletes every other worktree's metadata.

---

## Scenario 8 — Two worktrees at once

**Story**: Edge case. **Proves**: SC-008, FR-033.

```bash
cd <main checkout>
ddev worktree-new issue/ABC-701 &
ddev worktree-new issue/ABC-702 &
wait
```

**Expected**: both finish, both sites answer, neither reports a corrupted project. The start lock
serialises `ddev start`; everything else runs in parallel.

---

## Scenario 9 — Replace a stale database

**Story**: US7 (P2). **Proves**: FR-018.

```bash
cd <main checkout> && ddev drush sql:query "SELECT 1"   # make a change here
cd ~/Worktrees/demo/ABC-456
NAME=$(ddev worktree-info --json | grep -o '"name":"[^"]*"' | cut -d'"' -f4)
docker volume ls -q | grep "$NAME"           # note the non-database volumes
ddev worktree-refresh --yes
docker volume ls -q | grep "$NAME"           # the same non-database volumes survive
```

**Expected**: a new database copy, the build rerun, and every other volume kept. A search index must
survive a refresh; `ddev delete` would remove it.

---

## Scenario 10 — Inventory

**Story**: US6 (P2). **Proves**: FR-036, FR-037.

```bash
ddev worktree-list                           # from any checkout of the repository
ddev worktree-info --json | python3 -m json.tool   # must parse
```

**Expected**: every worktree with its branch, project name, status and URL. The `--json` output
parses, and carries `database.source` and `database.created`.

---

## Scenario 11 — Clean up after a tool that skipped teardown

**Story**: US8 (P3). **Proves**: FR-038.

```bash
cd ~/Worktrees/demo/ABC-702
NAME=$(ddev worktree-info --json | grep -o '"name":"[^"]*"' | cut -d'"' -f4)
cd ~ && git worktree remove ~/Worktrees/demo/ABC-702 --force

ddev worktree-prune                          # lists, deletes nothing
docker volume ls -q | grep -c "$NAME"        # still non-zero
ddev worktree-prune --yes
docker volume ls -q | grep -c "$NAME"        # 0
```

---

## Scenario 12 — The Hasselt migration

**Story**: SC-002, SC-003. **Proves**: Constitution VI — the add-on holds no project knowledge.

This is the acceptance test for the whole feature. Run it in a copy, not in the live checkout.

```bash
cd /Users/kimkennof/Sites/HASSELT_2019_D11
git rm .ddev/commands/host/worktree-new \
       .ddev/commands/host/worktree-provision \
       .ddev/commands/host/worktree-archive \
       .ddev/scripts/worktree-lib.sh \
       .ddev/scripts/guard-worktree.sh \
       .ddev/scripts/write-env-local.sh \
       .ddev/docker-compose.gitshared.yaml
ddev add-on get ausy-kimkennof/ddev-rd-worktrees
```

Then add the settings from [contracts/settings.md](./contracts/settings.md) to
`.ddev/config.yaml`, remove the two `pre-start` hooks that called the deleted scripts, and leave
`orca.yaml` **unchanged** — its `ddev worktree-provision` and `ddev worktree-archive` lines are the
add-on's commands now.

**Verify, in order**:

1. `ddev restart` in the main checkout. The main site answers on `hasselt.ddev.site`.
2. `ddev worktree-new issue/HASSRED-999`. The derived name is `hassred-999`, not a checksum.
3. All 47 subsite hostnames resolve as `<subsite>.hassred-999.ddev.site`. This is what
   `WORKTREE_BASE_HOST=hasselt` buys; without it they become
   `<subsite>.hasselt.hassred-999.ddev.site` (research D-05).
4. The dependency trees are present and the main checkout is unchanged:
   `ls ~/Worktrees/.../vendor` and `git -C <main checkout> status --short` is empty.
5. `ddev exec git status` reports `issue/HASSRED-999`.
6. A commit in the worktree runs GrumPHP and passes. This is the read-only mount proving itself.
7. `orca worktree create` and `orca worktree rm --run-hooks` both work, with no edit to `orca.yaml`.
8. An **existing** Hasselt worktree, provisioned by the old commands, keeps its project name and its
   database after one `ddev worktree-provision` (FR-043, research D-09). Check the name before and
   after.

**Timing** (SC-004): time step 2 and compare it with `ddev init` from an empty checkout. The
dependency-tree copy must make it faster.

---

## Automated equivalent

```bash
cd <add-on repo>
bats ./tests/test.bats --filter-tags '!release'
```

The `release` test installs the published repository, so it does not exercise local changes.

**Known coverage gap**: CI runs `ubuntu-latest` and `ubuntu-24.04-arm` only. The APFS `cp -c` clone
path in research D-06 runs on macOS alone and is never exercised by CI. The test asserts the `cp -R`
fallback; the clone path needs the manual run in scenario 12 step 4.

---

## Scenario-to-requirement map

| Scenario | Story | Proves |
| --- | --- | --- |
| 1 | US1 | SC-001, FR-007, FR-015 |
| 2 | US1 | FR-008, SC-007 |
| 3 | US4 | SC-006, FR-014 |
| 4 | US1 | FR-012 |
| 5 | US3 | SC-005, FR-010, FR-011, FR-032 |
| 6 | US2 | SC-001, FR-003, FR-009 |
| 7 | US5 | FR-029, FR-030 |
| 8 | edge | SC-008, FR-033 |
| 9 | US7 | FR-018 |
| 10 | US6 | FR-036, FR-037 |
| 11 | US8 | FR-038 |
| 12 | migration | SC-002, SC-003, SC-004, FR-043 |

**Not covered by any scenario above**: SC-003 (a Symfony project with no change to the add-on's
code) needs a second real project. US9 (pull-request checkout) needs code-host access. Both are
P3-or-later and belong in `tasks.md`.
