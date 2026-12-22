# Configuration

Every setting is optional. Every default produces a running site for a plain single-site project
with no setting at all.

## How settings are read

Settings are `web_environment` entries. The commands parse the YAML directly, so a setting applies
**before** the worktree's DDEV project exists. Changing one needs no `ddev restart`.

Precedence, highest first:

1. the worktree's own `.ddev/config.local.yaml`
2. the worktree's own `.ddev/config.yaml`
3. the source checkout's `.ddev/config.local.yaml`
4. the source checkout's `.ddev/config.yaml`
5. the default

Rules 3 and 4 matter for a branch that predates a setting: the worktree still gets the team's value,
taken from the checkout that created it, else from the main checkout. An empty value counts as
unset.

DDEV also passes these variables into the web container. Nothing there reads them.

A `web_environment` value must contain **no double quote**. DDEV wraps each entry in double quotes
when it writes `.ddev-docker-compose-base.yaml`. DDEV does not escape a double quote inside the
value. `ddev start` then fails with `yaml: line N: did not find expected key`. Use single quotes in
a command value instead.

## The settings

| Variable | Default | Purpose |
| --- | --- | --- |
| `WORKTREE_BASE_REF` | The remote's default branch, else `main` | Start point when `worktree-new` gets a branch that does not exist. |
| `WORKTREE_BASE_HOST` | The main project's DDEV name | The host the project's extra hostnames hang off. |
| `WORKTREE_DIR` | Beside the main checkout | Parent directory for a new checkout. `~` is expanded. |
| `WORKTREE_COPY_FILES` | `.ddev/config.local.yaml <docroot>/sites/default/settings.local.php` | Space-separated gitignored **files**, relative to the project root, copied when missing. |
| `WORKTREE_COPY_TREES` | empty | Space-separated gitignored **directories**, cloned from the source checkout. |
| `WORKTREE_DB` | `primary` | Default for `--db`. |
| `WORKTREE_BUILD_COMMAND` | Drupal 8+: `ddev drush deploy -y`; Drupal 7: `ddev drush updb -y`; else `none` | Runs on the host after a database copy. `none` skips it. |
| `WORKTREE_POST_COPY_COMMAND` | `none` | Runs on the host after the build command. |
| `WORKTREE_BUILD_FAILURE` | `fail` | `fail` exits 1. `warn` exits 0, so an agent tool carries on in the running site. |
| `WORKTREE_MOUNT_GIT` | `ro` | `ro`, `rw` or `false`. |
| `WORKTREE_EXTRA_VOLUMES` | empty | Extra docker volume names to delete on archive. |

## `WORKTREE_BASE_HOST`

Hostname rewriting turns `<sub>.<base host>` into `<sub>.<worktree name>`, and any other host into
`<host>.<worktree name>`.

The default base host is the main project's DDEV name, which is right when a project sets `name:`
in `config.yaml` and names its hosts after it.

A project that sets **no** `name:` gets its project name from the directory, which is usually not
what its hosts hang off. DDEV keeps the directory's case there, and DDEV turns each underscore into
a hyphen. The directory `HASSELT_2019_D11` therefore gives the project `HASSELT-2019-D11`. The
commands use that exact name to reach the project. They write every hostname in lower case, as DDEV
does. Without this setting, `alacarte.mysite` would become
`alacarte.mysite.<worktree>` instead of `alacarte.<worktree>`, and every subsite hostname would be
wrong. Set it to the shared label:

```yaml
web_environment:
    - WORKTREE_BASE_HOST=mysite
```

## `WORKTREE_COPY_TREES`

A new worktree is a clean checkout, so every gitignored dependency directory is missing, and
rebuilding them is the slowest part of startup. This setting clones them from the source checkout
instead. On APFS the clone is copy-on-write: seconds, and no extra disk until a file changes.

Each worktree still owns its copy, so a branch with its own lock file changes nothing elsewhere.
Directories are cloned, never symlinked: a symlink breaks in the web container, which mounts only
the worktree directory.

```yaml
web_environment:
    - WORKTREE_COPY_TREES=vendor node_modules web/core web/modules/contrib web/libraries/*
```

Two forms:

- **`vendor`** copies the whole directory.
- **`web/libraries/*`** copies only the children that the source checkout **ignores**. Use it when
  `.gitignore` excludes a directory and then re-includes some children: copying the parent would
  overwrite what Git checked out.

Rules:

- A directory the worktree already has is never replaced, not even with `--force`. Replacing it
  would discard work.
- The source checkout is never changed.
- A path leaving the project is refused.
- When the APFS clone is unavailable, a plain copy runs. If that fails too, the directory is
  skipped and the build step rebuilds it.

## `WORKTREE_MOUNT_GIT`

In a linked worktree, `.git` is a *file* pointing at a path outside the worktree, which the
container cannot reach, so every Git command there fails.

| Value | Effect |
| --- | --- |
| `ro` (default) | The shared Git directory is mounted read-only. Git reads work: status, log, the staged diff. |
| `rw` | Mounted writable. A tool can commit inside the container. |
| `false` | No mount. The next provision deletes the files the add-on wrote for it. |

`ro` is the default for two reasons. The container cannot see any other worktree's path, so a
`git worktree prune` there would delete every other worktree's metadata. And under Mutagen a write
would fill the index with the container's stat data.

A pre-commit tool that only reads the staged diff works under `ro`. Choose `rw` only when something
really writes through Git inside the container.

The mount is skipped whatever the value when DDEV's global `no_bind_mounts` is true, as for remote
Docker.

## Example: a plain project

No settings at all.

## Example: a multi-site Drupal project

```yaml
web_environment:
    - WORKTREE_BASE_REF=develop
    - WORKTREE_BASE_HOST=mysite
    - WORKTREE_COPY_TREES=vendor web/core web/modules/contrib web/themes/contrib node_modules web/libraries/*
    - WORKTREE_BUILD_COMMAND=ddev init-packages && ddev init-solr
    - WORKTREE_POST_COPY_COMMAND=ddev drush -l mysite subsite-replace-domain ${DDEV_SITENAME}.${DDEV_TLD} -y
    - WORKTREE_BUILD_FAILURE=warn
```

`WORKTREE_BUILD_COMMAND` and `WORKTREE_POST_COPY_COMMAND` run on the host, and the host shell
expands `${DDEV_SITENAME}` and `${DDEV_TLD}`. The commands set both to this worktree's own project
name and TLD, so the rewrite writes `mysite.<worktree name>.ddev.site`.

`WORKTREE_BUILD_FAILURE=warn` is worth setting wherever an agent tool runs the setup hook: the site
still comes up, and the output names the command to run again.
