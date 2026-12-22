# DDEV RD Worktrees Constitution

## Core Principles

### I. Add-On Contract First

`install.yaml` is the public contract of this add-on. DDEV copies each entry of
`project_files` into the project's `.ddev` directory. A file that is not listed does not
reach the user. `ddev_version_constraint` MUST cover every DDEV feature the add-on uses.
Raise the constraint in the same change that adds the feature. An older DDEV does not
always report the gap: it can ignore an unsupported file, install cleanly, and misbehave
later.

### II. Generated Files Stay Generated

This principle covers two kinds of file, and the rule differs per kind.

An **installed file** is a file that `ddev add-on get` copies into `.ddev`. Every installed
file MUST carry the `#ddev-generated` marker. DDEV uses the marker twice: it replaces a
marked file on a later `ddev add-on get`, even after the user edited it, and it deletes a
marked file on `ddev add-on remove`. A file without the marker counts as user-modified and
stays in place. So never ask a user to edit a marked file. Expose each setting as an
environment variable with a default, and document the command that sets it.

A **generated file** is a file that a command writes inside a user's checkout, such as a
per-worktree DDEV configuration. A generated file MUST say in its first lines which command
writes it, and it MUST stay out of the repository. A format that takes no comment is the one
exception: mark it through its path or its mount point instead. A command MUST refuse to
overwrite a file at a generated path that the command did not write.

### III. Install Is Proven By Tests

`tests/test.bats` MUST install the add-on and assert the result. Two paths stay covered:
install from the local directory, and install from the published repository. Each new
feature MUST add an assertion to `health_checks()`. A feature with no assertion is not
done. The tests are the only proof that the add-on works, because the add-on has no other
runtime check.

### IV. One Worktree, One Isolated DDEV Project

Each linked worktree MUST run its own DDEV project, with its own database and its own
hostnames. Two DDEV projects MUST NOT claim one FQDN. The main checkout keeps the primary
project.

The DDEV project name becomes part of every hostname, so it MUST use DNS-safe characters
only, and it MUST stay short. A project that joins a host prefix and the project name in one
label, as `<host>-<name>`, leaves the name less room than a project that puts the prefix in
a label of its own, as `<subsite>.<name>`. The Hasselt commands set the limit at 40
characters (`.ddev/scripts/worktree-lib.sh` line 90). The add-on MUST check the length
before it creates anything, and it MUST keep one name for the life of a worktree. A second
derivation drifts, and a command then deletes nothing.

Git MUST work inside the worktree's web container, because a linked worktree's `.git` is a
file that points outside the worktree. The mount mode is a setting with three values: read-only,
read-write and off. Read-only is the default, because the container cannot see any other worktree's
path, so a prune there would delete their metadata.

A command that compares `git rev-parse --git-dir` with `--git-common-dir` to tell a worktree from a
main checkout MUST resolve both to absolute physical paths first. Run from a subdirectory, Git
answers the first absolutely and the second relatively, and a naive comparison reports every main
checkout as a linked worktree.

Removal has two parts: first the DDEV environment, then the checkout. A checkout deleted
alone leaves orphan docker volumes, and the next worktree with that name reattaches a stale
database.

### V. Scope Discipline

Implement what the task asks, and no more. Do not add a restriction, a migration or a
configuration key that the task does not name. Do not choose a user-facing string on your
own: propose the options and wait for a decision. These limits keep the add-on small, and a
small add-on is one a user can audit before installation.

### VI. Configuration, Not Project Knowledge

This add-on serves every company project, Drupal and Symfony first. So it MUST hold no value
that belongs to one project: no branch name, no site alias, no database name, no dependency
path, no docker volume name, no drush command. Each such value is a setting with a default,
and the default MUST work for a plain single-site project with no setting at all. A project
type that the add-on cannot detect gets a documented setting, never a special case in the
code.

## Add-On Constraints

- The minimum DDEV version is `>= v1.25.4`, set in `install.yaml`.
- The add-on ships **no service container**. Every command is a DDEV host command, and the add-on
  needs no image of its own.
- A guard that must stop a start MUST ship with `fail_on_hook_fail: true` beside its hook. A failing
  `pre-start` hook does not stop `ddev start` on its own: DDEV reports a task failure and continues.
  Verified on DDEV v1.25.6.
- A DDEV configuration fragment this add-on installs MUST NOT set `override_config`, because that
  replaces a project's own hooks instead of adding to them.
- `.editorconfig` governs formatting: 2-space indent for `.bats`, `.sh`, `.yml` and `.yaml`,
  4 spaces elsewhere, LF endings, UTF-8, and a final newline.
- `GLOSSARY.md` holds the project's terms. Use a term exactly as it is written there. Do
  not use a term that `GLOSSARY.md` marks with `_Avoid_`.
- Documentation lives in `README.md`. Each new command and each new variable MUST appear in
  its tables.

## Development Workflow

- CI runs on a pull request, on a push to `main`, daily at 08:25 UTC, and on manual
  dispatch.
- CI skips a change that touches only `**.md` files, through `paths-ignore`. A
  documentation-only change therefore has no test result. Do not read the absence of a
  failure as a pass.
- The test matrix covers `ubuntu-latest` and `ubuntu-24.04-arm`, against DDEV `stable` and
  DDEV `HEAD`. A change MUST pass all four combinations.
- A failure against DDEV `HEAD` is a signal about an upcoming release. Report it; do not
  silence the job.
- Run `bats ./tests/test.bats --filter-tags '!release'` locally before you push. The
  `release` test installs the published repository, so it does not exercise local changes.
- Issues and specs live in GitHub Issues, through the `gh` CLI. See `AGENTS.md` for the
  repository and the pointers to the domain documents.

## Governance

This constitution supersedes other practice in this repository. On a conflict between this
file and a habit, this file wins.

An amendment needs two recorded changes: a version bump and a new **Last Amended** date.
Versioning follows semantic versioning. A removed or redefined principle is MAJOR. A new
principle or materially larger guidance is MINOR. A clarification or a wording fix is
PATCH. Write a Sync Impact Report while you review the amendment, then remove it before you
commit.

Every pull request MUST verify compliance with these principles. A reviewer who finds a
violation requests a change, or records why the violation is acceptable. Extra complexity
needs a written reason in the pull request description.

`AGENTS.md` and `GLOSSARY.md` give the runtime guidance for daily work. This file gives the
rules those documents must not contradict.

**Version**: 2.1.0 | **Ratified**: 2026-12-18 | **Last Amended**: 2026-12-21
