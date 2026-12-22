# Contract: Settings

**Date**: 2026-12-21 | **Plan**: [../plan.md](../plan.md)

Every setting is optional. Every default must produce a running site for a plain single-site project
with no setting at all (Constitution VI).

## How settings are read

Settings are `web_environment` entries in `.ddev/config.yaml` and `.ddev/config.local.yaml`. The
commands parse those files directly, so a setting applies **before** the worktree's DDEV project
exists (FR-023).

Precedence, highest first:

1. The worktree's own `.ddev/config.local.yaml`
2. The worktree's own `.ddev/config.yaml`
3. The source checkout's `.ddev/config.local.yaml`
4. The source checkout's `.ddev/config.yaml`
5. The default in the table below

Rules 3 and 4 are what FR-024 asks for: a worktree on a branch that predates a setting still gets
the team's value. An empty value counts as unset.

## The settings

| Variable | Default | Purpose | FR |
| --- | --- | --- | --- |
| `WORKTREE_NAME_PREFIX` | none | Reserved for a future path-based name rule. Unused while the ticket-key rule is the only rule. | FR-021 |
| `WORKTREE_BASE_REF` | The remote's default branch, else `main` | Start point when `create` is given a branch that does not exist. | FR-021, FR-009 |
| `WORKTREE_BASE_HOST` | The primary project's DDEV name | The host that subsite hostnames hang off. `<sub>.<base host>` becomes `<sub>.<worktree name>`; any other host becomes `<host>.<worktree name>`. | **delta, D-05** |
| `WORKTREE_DIR` | `$HOME/Worktrees/<project>` | Where `create` puts a new checkout. | FR-021 |
| `WORKTREE_COPY_FILES` | `.ddev/config.local.yaml <docroot>/sites/default/settings.local.php` | Space-separated gitignored **files**, relative to the project root, copied into a new worktree when missing. | FR-021 |
| `WORKTREE_COPY_TREES` | empty | Space-separated gitignored **directories**, relative to the project root, cloned from the source checkout. A trailing `/*` means "each gitignored child of this directory". | FR-021, FR-026, FR-047 |
| `WORKTREE_DB` | `primary` | Default for `--db`. | FR-016 |
| `WORKTREE_BUILD_COMMAND` | `ddev drush deploy -y` for Drupal 8 and later; `ddev drush updb -y` for Drupal 7; `none` for every other project type | Runs in the worktree after a database copy. `none` skips it. | FR-019 |
| `WORKTREE_POST_COPY_COMMAND` | `none` | Runs after `WORKTREE_BUILD_COMMAND`. For rewriting site or domain records that carry the primary project's hostname. | FR-021 |
| `WORKTREE_BUILD_FAILURE` | `fail` | What `start` and `refresh` do when the build fails, after printing the URLs and the command to rerun. `fail` exits 1. `warn` exits 0, so an agent tool carries on in the running site. | FR-020 |
| `WORKTREE_MOUNT_GIT` | `ro` | `ro` mounts the shared Git directory read-only in the web container. `rw` mounts it writable. `false` turns the mount off and deletes the files the add-on wrote for it. | FR-029, FR-030, **D-04** |
| `WORKTREE_EXTRA_VOLUMES` | empty | Space-separated docker volume names to delete on `remove`, beyond those the Compose label finds. Normally unnecessary. | FR-021, FR-011 |

## Validation

| Variable | Rejected values | Behaviour |
| --- | --- | --- |
| `WORKTREE_MOUNT_GIT` | anything but `ro`, `rw`, `false` | Fail with the three allowed values named |
| `WORKTREE_BUILD_FAILURE` | anything but `fail`, `warn` | Fail with both allowed values named |
| `WORKTREE_COPY_FILES` | a path leaving the project (`..`, absolute) | Warn, skip that entry, continue |
| `WORKTREE_COPY_TREES` | a path leaving the project | Warn, skip that entry, continue |
| `WORKTREE_EXTRA_VOLUMES` | a volume that does not exist | Ignore silently; removal is idempotent |

`WORKTREE_MOUNT_GIT` is overridden to off, whatever its value, when DDEV's global
`no_bind_mounts` is true. A host path cannot be mounted with remote Docker.

## Example: a plain project

No settings. The defaults produce a worktree with its own project, hostnames and a copy of the main
database.

## Example: the Hasselt project

Team settings in `.ddev/config.yaml`:

```yaml
web_environment:
    - WORKTREE_BASE_REF=5.x-redesign
    - WORKTREE_BASE_HOST=hasselt
    - WORKTREE_COPY_TREES=vendor .otto/vendor drush/contrib web/core web/modules/contrib web/themes/contrib web/profiles/contrib node_modules web/themes/custom/ocelot_hasselt_base/node_modules web/libraries/*
    - WORKTREE_BUILD_COMMAND=ddev init-packages && ddev init-otto && ddev init-solr
    - WORKTREE_BUILD_FAILURE=warn
```

A personal override in `.ddev/config.local.yaml` that skips the build:

```yaml
web_environment:
    - WORKTREE_BUILD_COMMAND=none
```

**`WORKTREE_POST_COPY_COMMAND` for Hasselt**: the value rewrites the subsite domain records.
Build it from DDEV's own variables rather than a literal hostname, so it survives a rename:

```
ddev drush -l <site> subsite-replace-domain ${DDEV_SITENAME}.${DDEV_TLD} -y && ddev drush -l <site> cr
```

**Open, Hasselt-side**: `ddev init` is a composite that includes `init-project`. The build command
above leaves `init-project` out, because the database already carries the restored data when the
build runs. Verify during migration whether `init-project` is safe to run against a restored
database (research D-11).

## Audit rule

This table is the audit surface for Constitution VI. A value that belongs to one project — a branch
name, a site alias, a database name, a dependency path, a volume name, a drush command — must appear
in the "Hasselt" example and **never** in the add-on's code or in the Default column.
