# Phase 0 Research: Worktree DDEV Environments

**Date**: 2026-12-21
**Spec**: [spec.md](./spec.md)
**Status**: All three spec-level `NEEDS CLARIFICATION` markers are resolved by user decision.

Every claim below names the file and the line it comes from. Two checkouts are the evidence:

- **Fire** = `fourkitchens/ddev-fire-worktrees`, read at `/Users/kimkennof/Downloads/ddev-fire-worktrees-main`.
- **Hasselt** = `/Users/kimkennof/Sites/HASSELT_2019_D11`.

---

## D-01: Reuse Fire's code, do not write a new implementation

**Decision**: Port `fire-worktrees/lib.sh` and the seven host commands into this add-on. Rename the
`fw::` function prefix to `rdw::`. Keep the Apache License 2.0 header and add a `NOTICE` file that
names Four Kitchens as the origin.

**Rationale**:

- Both repositories carry the Apache License 2.0 (`LICENSE` line 1 in each). A port needs
  attribution, not permission.
- `lib.sh` line 4 states the constraint this project also has: "Keep this file compatible with
  Bash 3.2, the macOS default, and avoid jq, yq and Python". A scan of all 1619 lines finds no
  `declare -A`, no `mapfile`, no `readarray`, no `declare -n`, no `${var^^}` and no `coproc`. The
  file runs on the macOS system Bash as it stands.
- The hard parts are already solved and would cost weeks to redo: the `noclobber` start lock
  (`lib.sh` lines 417 to 511), the worktree registry (lines 528 to 628), snapshot selection by
  database type and version (lines 683 to 744), and YAML reading without `yq` (lines 115 to 232).

**Alternatives considered**:

- *Write from scratch*: rejected. It repeats solved work and loses the parallel-start locking that
  SC-008 requires.
- *Depend on Fire as an upstream add-on*: rejected. FR-021 needs settings that Fire does not have
  (dependency-tree copying, a post-copy command, a base host), and an add-on cannot extend another
  add-on's commands.

---

## D-02: FR-044 — command names and setting prefix

**Decision** (user, 2026-12-21, revised): commands are unprefixed `worktree-*`, settings are
`WORKTREE_*`.

| Command | In Hasselt today | Story |
| --- | --- | --- |
| `ddev worktree-provision` | same name | US1 (P1) |
| `ddev worktree-new` | same name | US2 (P1) |
| `ddev worktree-archive` | same name | US3 (P1) |
| `ddev worktree-refresh` | none | US7 (P2) |
| `ddev worktree-info` | none | US6 (P2) |
| `ddev worktree-list` | none | US6 (P2) |
| `ddev worktree-prune` | none | US8 (P3) |

**Rationale**: the three P1 commands keep the names Hasselt uses today, so `orca.yaml` needs no edit
and no developer retrains. The four new commands take Fire's verbs, unprefixed. The settings take
Fire's `WORKTREE_*` names, so Fire's documentation and agent-tool recipes transfer unchanged.

**Consequences**:

- **FR-042's install warning becomes load-bearing.** Every command name this add-on ships is a name
  Hasselt already has on disk, and `worktree-start` is also a Fire alias
  (`commands/host/fire-worktree-start` line 7). Installing over either without deleting the old
  files leaves two commands of one name. `post_install_actions` must name each file it finds, and
  the migration document must list all seven Hasselt files. See `contracts/commands.md`.
- Hasselt's `orca.yaml` lines 24 and 25 stay exactly as they are: `setup: ddev worktree-provision`
  and `archive: ddev worktree-archive`. `worktree-archive` accepts `--keep-checkout` and `--yes`
  but does not need them, because it never touches the checkout and never prompts.
- The `RD_WORKTREES_DOCKER_IMAGE` row in `README.md` goes away with the scaffold service
  (D-13). No `RD_WORKTREES_*` variable survives.
- **Verbs are derived, not decided by the user.** The user chose the unprefixed style and the
  variable prefix. `provision`, `new` and `archive` follow from "exactly Hasselt's current command
  names"; `refresh`, `info`, `list` and `prune` are Fire's verbs with the prefix stripped. Correct
  any verb before `/speckit-tasks`.
- **Generated file names stay prefixed, deliberately.** `config.rd-worktree.local.yaml`,
  `docker-compose.rd-worktree-git.yaml`, `config.rd-worktrees.yaml`, `rd-worktrees/lib.sh` and the
  `rd-worktree-seed-*` snapshot prefix are state, not user-facing names. Two add-ons that both wrote
  `config.worktree.local.yaml` would fight over one file, which no install warning can fix. Fire
  uses `config.worktree.local.yaml` and `fire-worktree-seed-*`, so these names stay distinct from
  both Fire's and Hasselt's.

**Alternatives considered**: `rd-worktree-*` with `RD_WORKTREES_*` (no name can collide, but every
Fire documentation reference must be rewritten and `orca.yaml` changes); `rd-worktree-*` with
`WORKTREE_*` (Fire's documentation transfers, but the two add-ons share variable names).
---

## D-03: FR-045 — DDEV project name derivation

**Decision** (user, 2026-12-21): the ticket-key rule, with a path fallback. In order:

1. The name in this worktree's own generated configuration file, if one exists.
2. The name in a legacy generated file (see D-09).
3. The first ticket key in the worktree directory name, lowercased.
4. The first ticket key in the branch name, lowercased.
5. The slug of the worktree directory name.

**Rationale**: this is Hasselt's rule (`.ddev/scripts/worktree-lib.sh` lines 69 to 97), so SC-002
holds. Rule 1 first is load-bearing: that comment at lines 62 to 66 records why a second derivation
leaves docker volumes behind. The names stay readable (`hassred-210`), which matters because every
subsite hostname carries the project name.

**Ticket-key pattern**: `[A-Z][A-Z0-9]+-[0-9]+`, case-insensitive, first match only
(`worktree-lib.sh` line 34). The `|| true` there is load-bearing and must survive the port: `grep`
exits 1 on no match, and the callers run under `set -euo pipefail`.

**Consequences and open risks**:

- Two worktrees for one ticket collide, unless their directory names differ enough that rule 3
  gives different keys — which it does not, because both carry the same key. Spec edge case at
  `spec.md` line 168 names this. **Mitigation**: FR-012's pre-existing-volume refusal turns the
  collision into a refusal with a named remedy, not silent stale data. That is the same behaviour
  Hasselt has today.
- A rule-5 name is not unique across checkout paths. Same mitigation.
- Fire's path-checksum rule (`lib.sh` lines 1451 to 1469) is not used. Keep its code reachable
  behind a later setting if the collision risk ever bites; do not build that setting now
  (Constitution V).

---

## D-04: FR-046 — Git mount access level

**Decision** (user, 2026-12-21): a setting, `WORKTREE_MOUNT_GIT`, taking `ro`, `rw` or `false`.
Default `ro`.

**Rationale**:

- Read-only is right for the default. Fire's reasons (`lib.sh` lines 1235 to 1240) are real: the
  container cannot see any other worktree's path, so `git worktree prune` inside it deletes every
  other worktree's metadata; and under Mutagen a write fills the index with the container's stat
  data.
- Read-only is enough for Hasselt. Its Git hooks run on the host and call into the container through
  `EXEC_GRUMPHP_COMMAND: ddev exec php` (`grumphp.yml` line 52). GrumPHP's pre-commit task reads the
  staged diff. `grumphp.yml` lines 53 to 55 set `fixer.enabled: true` with `fix_by_default: false`,
  so GrumPHP does not write through Git on its own.
- The `rw` value exists because that claim has a limit: a developer who accepts the GrumPHP fixer
  prompt, or any future tool that commits inside the container, needs write access. Hasselt mounts
  read-write today (`docker-compose.gitshared.yaml` line 15), so `rw` is also the migration escape
  hatch if a behaviour turns up that read-only breaks.

**Consequences**: Fire's `WORKTREE_MOUNT_GIT` is boolean (`lib.sh` lines 1213 to 1222). The port
takes a third value, so `rdw::mounts_git` becomes a three-way accessor and `rdw::write_git_mount`
takes the mode. `false` keeps Fire's behaviour of deleting the mount files it wrote.

**Unchanged from Fire**: when DDEV's global `no_bind_mounts` is true, the mount is skipped whatever
the setting says (`lib.sh` line 1221).

---

## D-05: Hostname rewriting needs a base-host setting

**This is a parity break that SC-002 fails without.**

**Finding**: Fire rewrites `additional_hostnames` against the *primary project name*
(`rdw::rewrite_hostnames DIR PRIMARY NAME`, `lib.sh` lines 349 to 360): a host ending in
`.PRIMARY` becomes `<sub>.NAME`, any other host becomes `<host>.NAME`.

Hasselt rewrites against the *first entry of `additional_hostnames`* (`worktree-provision` line 97,
`BASE_HOST`), which is `hasselt` (`.ddev/config.yaml` line 7).

Hasselt's `config.yaml` sets no `name:`, so DDEV derives the primary name from the directory:
`hasselt-2019-d11`. Under Fire's rule, `alacarte.hasselt` does not end in `.hasselt-2019-d11`, so it
becomes `alacarte.hasselt.<name>` instead of `alacarte.<name>`. All 47 subsite hostnames break.

**Decision**: add `WORKTREE_BASE_HOST`. Default: the primary project name, which is Fire's
behaviour unchanged. Hasselt sets `WORKTREE_BASE_HOST=hasselt`.

**Alternatives considered**:

- *Infer the base host as the first `additional_hostnames` entry when the primary name matches no
  host's suffix*: rejected. It is invisible magic, and it changes behaviour for projects that happen
  to list an unrelated host first.
- *Ask Hasselt to set `name: hasselt` in its committed `config.yaml`*: rejected. It renames the
  primary DDEV project, which orphans its existing volumes.

**Spec delta**: `WORKTREE_BASE_HOST` is not in FR-021's enumeration. Flagged for the user.

---

## D-06: Dependency-tree copying has no equivalent in Fire

**Finding**: Fire's `WORKTREE_COPY_FILES` copies *files only*. `rdw::copy_missing` tests `[[ -f ... ]]`
and runs a plain `cp` (`lib.sh` lines 1046 to 1052). There is no directory path anywhere in it.

Hasselt copies nine gitignored directories, about 1.6 GB, with `cp -Rc` for an APFS
copy-on-write clone (`worktree-provision` lines 138 to 187). That is the whole of SC-004: without
it, every new worktree rebuilds every dependency.

**Decision**: add `WORKTREE_COPY_TREES`, a space-separated list of directories relative to the
project root. For each entry:

1. Skip, with a message, when the source checkout does not have it.
2. Skip, with a message, when the worktree already has it. `--force` must not replace a tree
   (FR-027; `worktree-provision` lines 160 to 165 records why: it would discard local work).
3. Try `cp -Rc` (APFS clone). On failure, `rm -rf` the destination first, then `cp -R`
   (FR-028). The `rm -rf` is load-bearing: `worktree-provision` lines 176 to 179 records that a
   failed `cp -Rc` leaves a directory behind, and `cp -R src existing-dir` then builds `vendor/vendor`.
4. On a failed plain copy, warn, remove the partial directory, and let the build step rebuild it.

**Decision on the `web/libraries` case**: Hasselt needs a second rule, not a second setting. Its
`.gitignore` ignores `/web/libraries/*` and then un-ignores four tracked children, so copying the
parent would overwrite what Git checked out (`worktree-provision` lines 189 to 209). Support a
trailing `/*` in an entry: `web/libraries/*` means "each child of `web/libraries` that
`git check-ignore` reports as ignored in the source checkout". One setting, two forms.

**Spec delta**: FR-021 names "the dependency directories copied from the main checkout", so the
setting is in scope. The `/*` form is an added rule; flagged for the user.

---

## D-07: Extra volumes need no setting, but FR-021 asks for one

**Finding**: Fire discovers volumes by Docker Compose label:
`docker volume ls -q --filter "label=com.docker.compose.project=ddev-<name>"`
(`rdw::project_volumes`, `lib.sh` lines 392 to 394), and `rdw::delete_project` removes every volume
that returns (lines 404 to 415). Hasselt hardcodes three volume names
(`worktree-archive` line 60). Label discovery covers Hasselt's Solr volume, because the Solr add-on
creates it through the project's Compose files.

**Decision**: use label discovery as the mechanism. Ship `WORKTREE_EXTRA_VOLUMES` as an
empty-by-default escape hatch, because FR-021 states it MUST be a setting, and because a volume
created outside Compose carries no such label.

**Open item for implementation**: confirm whether `ddev-<name>-snapshots` carries the Compose label.
Hasselt removes it explicitly (`worktree-archive` line 60). If it does not, it is the first default
entry for `WORKTREE_EXTRA_VOLUMES` — or better, a named step, since every project has one.

---

## D-08: The guard (US4, FR-014) has no equivalent in Fire, and FR-005 constrains how it ships

**Finding**: Fire has no guard. Its `install.yaml` registers no hooks. Hasselt's guard is a
`pre-start` hook in the *committed* `config.yaml` (line 58) that runs
`.ddev/scripts/guard-worktree.sh`. That script exits 0 unless the checkout is a linked worktree with
no `config.local.yaml` (lines 22 to 32).

FR-005 forbids changing any committed project file, so the add-on cannot write that hook into
`config.yaml`.

**Decision**: ship the guard as two *installed* files, both listed in `install.yaml` and both
carrying `#ddev-generated`:

- `commands/host/...` is wrong for this; a guard must run before every start, not on demand.
- `config.rd-worktrees.yaml`, holding **only** a `hooks.pre-start` entry and **no**
  `override_config` key, plus `rd-worktrees/guard.sh` holding the logic.

**Marker test**: the guard refuses when the checkout is a linked worktree
(`git rev-parse --git-dir` differs from `--git-common-dir`; `guard-worktree.sh` line 26) and the
add-on's own generated configuration file is absent. It must test *our* generated file, not
`config.local.yaml` — see D-09.

**RESOLVED on 2026-12-21 by task T040**: DDEV **appends** `hooks` across `config.*.yaml` when the
extra file sets no `override_config`. Verified with a throwaway project carrying a `pre-start` and a
`post-start` hook in its own `config.yaml`, plus a `pre-start` hook in an add-on-style
`config.rd-worktrees.yaml`. `ddev start` printed all three lines: `PROJECT_OWN_PRESTART`,
`ADDON_PRESTART` and `PROJECT_OWN_POSTSTART`. The guard therefore ships as an installed file, and
the documented fallback is not needed. A project's own hooks survive the add-on's.

---

## D-15: `fail_on_hook_fail` is required, or the guard does not guard

**Found on 2026-12-21 by running it, not by reading.**

**Finding**: a failing `pre-start` hook does **not** stop `ddev start` on DDEV v1.25.6. The guard
printed its refusal and exited 1, and DDEV answered:

```
A task failure does not mean that DDEV failed, but your hook configuration has a command that failed.
```

and then started the project. The unprovisioned worktree came up and claimed
`alacarte.rdwsite.ddev.site` and `shop.rdwsite.ddev.site` from the primary project — the exact
collision US4 exists to prevent. SC-006 failed.

**Decision**: the installed `config.rd-worktrees.yaml` sets `fail_on_hook_fail: true` beside the
hook. Retested: `ddev exec` in an unprovisioned worktree then exits 1, no container starts, and the
project does not appear in `ddev list`.

**Consequence for the reference project**: Hasselt's `.ddev/config.yaml` registers
`exec-host: bash .ddev/scripts/guard-worktree.sh` as a `pre-start` hook and sets no
`fail_on_hook_fail`. On this DDEV version its guard therefore prints a refusal and lets the start
continue. Worth checking against the DDEV version Hasselt runs, and worth fixing there even before
this add-on lands.

**Second finding from the same run**: a guard only guards when the worktree's own branch carries the
add-on's files. The first test copied the corrected config into the main checkout alone, and the
worktree kept the committed version and started regardless. This is why FR-040 requires the project
to commit the installed files.

**Third finding**: the collision needs a project whose `config.yaml` sets no `name:`. With a `name:`,
DDEV refuses on its own ("a project in running state already exists for <name>"). Hasselt sets no
`name:`, so it is exposed; a project that sets one is protected by DDEV before the guard runs.

---

## D-09: The provisioned marker must be the add-on's own file, not `config.local.yaml`

**Finding**: Hasselt keys three separate things on `config.local.yaml` — the guard
(`guard-worktree.sh` line 30), the idempotency check (`worktree-provision` line 39) and name rule 0
(`worktree-lib.sh` lines 76 to 78). Fire treats `config.local.yaml` as a *user* file: it is the first
default entry of `WORKTREE_COPY_FILES` (`lib.sh` line 1033), copied from the source checkout.

Both cannot be true. A copied user file would mark an unprovisioned worktree as provisioned.

**Decision**: the add-on writes `config.rd-worktree.local.yaml` and keys everything on that file.
`config.local.yaml` stays a user file and keeps being copied.

**Ordering check**: DDEV reads `config.*.yaml` in alphabetical order, and the last file wins.
`config.rd-worktree.local.yaml` sorts after `config.local.yaml` (`r` > `l`), so a copied
`config.local.yaml` cannot override the worktree's project name. Fire relies on the same ordering
with `config.worktree.local.yaml` (`lib.sh` line 7) and guards it: `rdw::start_steps` lines 1425 to
1434 fail the start when any later-sorting `config.*.yaml` sets `name:`. Keep that check.

**Migration from Hasselt**: an existing Hasselt worktree carries its project name in a
`config.local.yaml` whose first line is
`# Generated by 'ddev worktree-provision'. Not committed: this worktree runs`
(`worktree-provision` line 100). On first `worktree-provision` in such a worktree:

1. Read `name:` out of it, so the worktree keeps its database and volumes (FR-043).
2. Write `config.rd-worktree.local.yaml` with that name.
3. Delete the old file. It is a generated file, not a user file, and leaving it would make
   `WORKTREE_COPY_FILES` propagate stale hostnames into the next worktree.

This mirrors Fire's own legacy path for `config.worktree.yaml` (`lib.sh` lines 283 to 292, 1480 to
1482).

---

## D-10: Hostname length — check the rendered hostname, not a fixed name length

**Finding**: Hasselt caps the derived name at 40 characters (`worktree-lib.sh` lines 88 to 94),
because subsite hostnames are `<subsite>.<name>.ddev.site`. Fire checks each DNS *label* of each
rendered hostname against 63 (`rdw::check_hostname`, `lib.sh` lines 332 to 345).

**Decision**: use Fire's per-label check on the rendered hostnames. The constitution (Principle IV)
calls 40 "a sourced example", not a rule, and a per-label check is both correct and
project-agnostic. In `<subsite>.<name>.ddev.site` the subsite and the name are *separate* labels, so
Hasselt's 40 was conservative by roughly 23 characters.

**FR-003 requires the check run before anything is created.** `worktree-new` therefore predicts
the name from the branch and runs the same check before `git worktree add`, as Hasselt does
(`worktree-new` lines 45 to 54).

---

## D-11: Build order — Hasselt's `ddev init` cannot be the build command as it stands

**Finding**: Hasselt's order is `ddev init` (line 222), then `ddev snapshot restore` (line 228), then
the domain rewrite (lines 233 to 234). Fire's order is `ddev start --seed-snapshot=<snap>`
(`lib.sh` line 1519), then `ddev composer install` (line 1529), then `WORKTREE_BUILD_COMMAND`
(line 1535).

`ddev init` is a composite: `ddev start`, `init-packages`, `init-otto`, `init-project`, `init-solr`
(`.ddev/commands/host/init`). Under Fire's order the database already carries the restored data when
the build runs, so `init-project` would run against a populated site.

**Decision**: keep Fire's order. The add-on takes two settings, not one:

- `WORKTREE_BUILD_COMMAND` — runs after the database copy.
- `WORKTREE_POST_COPY_COMMAND` — the site or domain record rewrite (FR-021 names it).

Hasselt sets them to the decomposed steps, for example
`WORKTREE_BUILD_COMMAND=ddev init-packages && ddev init-otto && ddev init-solr` and
`WORKTREE_POST_COPY_COMMAND=ddev drush -l hasselt subsite-replace-domain $DDEV_SITENAME.$DDEV_TLD -y && ddev drush -l hasselt cr`.

**Open item, Hasselt-side, not add-on code**: whether `ddev init-project` is safe to run against a
restored database, or must be left out of the Hasselt build command. Verify during migration.

**Keep from Fire**: `rdw::check_copy` (`lib.sh` lines 1304 to 1320) runs before the build and skips
it when the restore produced no tables, so a half-restored copy leaves the site up instead of
running a build against empty data.

---

## D-12: Seeding — use `ddev start --seed-snapshot`, not restore-after-start

**Decision**: Fire's approach. `ddev start --seed-snapshot=<file>` (`lib.sh` line 1519), which
`install.yaml` line 8 already names as the reason for the `>= v1.25.4` floor.

**Rationale**: it seeds at first start, so there is no window where the project runs with an empty
database. Hasselt's two-step (`ddev snapshot --name` in the main checkout, `ddev snapshot restore` in
the worktree) needs the same `--name` on both sides, which is exactly the drift its own
`worktree-lib.sh` header warns about.

**Keep from Fire**: seed snapshots are named `<prefix>-<timestamp>` and only the newest is kept
(`lib.sh` lines 695 to 706), and selection filters on the worktree's own database type and version
(lines 714 to 720). Hasselt runs MySQL 8.4 (`config.yaml` lines 50 to 52); Fire's test is
`"$f" != *"-${type}_${version}."*`, which is server-agnostic and needs no change.

**Consequence for FR-011**: the seed artefact lives in the *main* checkout's `.ddev/db_snapshots`.
Removal must delete it. Hasselt has two such files right now
(`.ddev/db_snapshots/worktree-issue-hassred-130-mysql_8.4.zst` and `-209-`), which is the leak
FR-011 closes.

---

## D-13: The placeholder service is removed

**Finding**: `docker-compose.rd-worktrees.yaml` runs `ddev/ddev-utilities:latest` with
`sleep infinity`. It is the `ddev add-on` scaffold. Nothing in the spec needs a service container:
every command is a host command.

**Decision**: remove `docker-compose.rd-worktrees.yaml` from `project_files`, delete the file, and
rewrite the `README.md` usage and customization tables. `RD_WORKTREES_DOCKER_IMAGE` goes with it.

**Note**: the constitution's Add-On Constraints still say "The default image is
`ddev/ddev-utilities:latest`, overridable per project." That line becomes false with this change and
needs a constitution amendment (PATCH or MINOR) in the same change.

---

## D-14: Testing

**Decision**: extend `tests/test.bats`. Constitution Principle III requires each feature to add an
assertion to `health_checks()`.

The existing `setup()` creates one plain DDEV project. Worktree behaviour needs a real Git
repository with a linked worktree, so add a helper that `git init`s the test project, commits, and
runs `git worktree add`. Per-story assertions then live in tagged tests so the P1 set can run alone.

CI already covers `ubuntu-latest` and `ubuntu-24.04-arm` against DDEV `stable` and `HEAD`
(constitution, Development Workflow). **macOS is not in the matrix**, yet the APFS `cp -c` path in
D-06 only runs there. It must degrade to `cp -R` on Linux, and the test must assert the fallback,
since CI can never exercise the clone path.

---

## Resolved unknowns

| Spec marker | Resolution |
| --- | --- |
| FR-044 command names and setting prefix | D-02, user decision |
| FR-045 project name derivation | D-03, user decision |
| FR-046 Git mount access level | D-04, user decision |

## Open items carried into Phase 1

| Item | Where | Blocks |
| --- | --- | --- |
| ~~DDEV `hooks` merge semantics~~ — **RESOLVED** (T040): DDEV appends | D-08 | nothing |
| ~~Is `ddev-<name>-snapshots` Compose-labelled?~~ — **RESOLVED** (T053): `ddev delete` leaves it; removed explicitly | D-07 | nothing |
| Is `ddev init-project` safe against a restored database? | D-11 | Hasselt migration, SC-002 |
| `WORKTREE_BASE_HOST` is not in FR-021's list | D-05 | spec amendment |
| `/*` form in `WORKTREE_COPY_TREES` | D-06 | spec amendment |
| Constitution names a default image the add-on no longer has | D-13 | constitution amendment |
