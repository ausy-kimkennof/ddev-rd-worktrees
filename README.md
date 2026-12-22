[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![tests](https://github.com/ausy-kimkennof/ddev-rd-worktrees/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/ausy-kimkennof/ddev-rd-worktrees)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/commits)
[![release](https://img.shields.io/github/v/release/ausy-kimkennof/ddev-rd-worktrees)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/releases/latest)

# DDEV RD Worktrees

## Overview

This add-on gives each Git worktree of a [DDEV](https://ddev.com/) project its own DDEV project,
database and hostnames, so several branches run side by side. A pre-start guard stops an
unprovisioned worktree from claiming the main project's hostnames.

It works for Drupal and Symfony projects alike. Every project-specific value is a setting.

## Installation

```bash
ddev add-on get ausy-kimkennof/ddev-rd-worktrees
ddev restart
```

**Commit the `.ddev` directory afterwards.** A new worktree holds only the files its branch holds,
so a branch without these commands cannot provision itself.

Add these three lines to the project's `.gitignore`:

```gitignore
/.ddev/config.rd-worktree.local.yaml
/.ddev/docker-compose.rd-worktree-git.yaml
/.ddev/rd-worktree-git
```

## Usage

| Command | Description |
| ------- | ----------- |
| `ddev worktree-new <branch>` | Create a worktree for a branch and provision its environment |
| `ddev worktree-provision` | Give the worktree you are in its own DDEV project, hostnames and database |
| `ddev worktree-archive` | Delete this worktree's DDEV project, volumes and seed snapshot, and keep the checkout |
| `ddev worktree-refresh` | Replace this worktree's database with a new copy, keeping its other volumes |
| `ddev worktree-info` | Show this worktree's project, status, URLs and database source (`--json` for a tool) |
| `ddev worktree-list` | List every worktree of the repository with its branch, project, status and URL |
| `ddev worktree-prune` | Find and delete the environments of worktrees whose checkout is gone |

Every command takes `--help`.

```bash
ddev worktree-new HASSRED-210-widget      # create and provision in one step
cd ../myproject-hassred-210-widget
ddev worktree-archive                     # before you remove the checkout
```

## Configuration

Every setting is optional, and every default produces a running site for a plain single-site
project. Put team settings in `web_environment` in `.ddev/config.yaml`, and personal ones in
`.ddev/config.local.yaml`, which wins.

| Variable | Default | Purpose |
| -------- | ------- | ------- |
| `WORKTREE_BASE_REF` | The remote's default branch, else `main` | Start point for a new branch |
| `WORKTREE_BASE_HOST` | The main project's DDEV name | The host that the project's extra hostnames hang off. `<sub>.<base host>` becomes `<sub>.<worktree>` |
| `WORKTREE_DIR` | Beside the main checkout, as `<project>-<slug>` | Parent directory for a new checkout |
| `WORKTREE_COPY_FILES` | `.ddev/config.local.yaml <docroot>/sites/default/settings.local.php` | Gitignored **files** copied into a new worktree |
| `WORKTREE_COPY_TREES` | empty | Gitignored **directories** cloned from the source checkout. A trailing `/*` copies only the ignored children |
| `WORKTREE_DB` | `primary` | Default for `--db` |
| `WORKTREE_BUILD_COMMAND` | `ddev drush deploy -y` for Drupal 8+, `ddev drush updb -y` for Drupal 7, else `none` | Runs after a database copy |
| `WORKTREE_POST_COPY_COMMAND` | `none` | Runs after the build, for rewriting site or domain records |
| `WORKTREE_BUILD_FAILURE` | `fail` | `warn` exits 0 so an agent tool carries on in a running site |
| `WORKTREE_MOUNT_GIT` | `ro` | `ro`, `rw` or `false` for the shared Git directory in the web container |
| `WORKTREE_EXTRA_VOLUMES` | empty | Extra docker volumes to delete on archive. Rarely needed |

See [docs/configuration.md](docs/configuration.md) for the detail, and
[docs/migrating.md](docs/migrating.md) to replace a project's own worktree commands.

## How the guard works

A project's committed `config.yaml` usually carries the main project's `additional_hostnames`, and
often no `name:`. In an unprovisioned worktree, DDEV would then invent a project name from the
directory and claim those hostnames, and the main site would answer from the wrong checkout.
`ddev exec` and `ddev drush` start a project on demand, so this happens without anyone typing
`ddev start`.

The add-on installs `config.rd-worktrees.yaml`, which registers a `pre-start` hook and sets
`fail_on_hook_fail: true`. Both parts are needed: without `fail_on_hook_fail`, DDEV prints a failing
hook's output, calls it a task failure and starts the project anyway.

That file sets no `override_config`, so a project's own hooks keep running.

## Agent tools

An agent tool needs two lines. For Orca, in `orca.yaml`:

```yaml
version: 1
scripts:
  setup: ddev worktree-provision
  archive: ddev worktree-archive
```

Neither command prompts, and `worktree-provision` exits 0 when there is nothing to do, so a tool
that re-runs its setup hook does not fail. See [docs/agent-tools.md](docs/agent-tools.md).

## Credits

A port of [`fourkitchens/ddev-fire-worktrees`](https://github.com/fourkitchens/ddev-fire-worktrees),
Apache License 2.0. See [NOTICE](NOTICE) for the changes.

**Maintained by [@ausy-kimkennof](https://github.com/ausy-kimkennof)**
