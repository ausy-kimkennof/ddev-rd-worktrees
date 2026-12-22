# Choosing the database

A new worktree copies the main checkout's database by default. `worktree-new`,
`worktree-provision` and `worktree-refresh` all take `--db=<source>` and `--no-build`. Without
`--db` they use `WORKTREE_DB`, else `primary`.

| `--db` | The worktree's database |
| --- | --- |
| `primary` | A new snapshot of the main checkout's DDEV database. |
| `latest` | The newest `rd-worktree-seed-*` snapshot already in the main checkout, without taking a new one. Faster when you create several worktrees in a row. |
| `fresh` | An empty database. |
| A snapshot file | That `ddev snapshot` file. |
| A SQL dump | Imported with `ddev import-db`. Accepts `.sql`, `.sql.gz`, `.sql.bz2`, `.sql.xz`, `.mysql`, `.mysql.gz`, `.zip`, `.tgz`, `.tar.gz`. |

A path is read from the directory you run the command in.

## When the database is copied

Only when the worktree has none yet, so a rerun keeps its data. A snapshot is restored at first
start through `ddev start --seed-snapshot`, so there is no window where the project runs on an empty
database. A SQL dump is imported once the project is up.

After a copy the add-on runs `WORKTREE_BUILD_COMMAND`, then `WORKTREE_POST_COPY_COMMAND`, so the
data matches the branch's code and the site records point at this worktree's hostname. With
`--no-build` it prints both commands instead.

Before the build it checks the copy, because a restore can stop partway and still report success. A
copy with no tables looks incomplete: the add-on warns, skips the build and exits 0, so the site
stays up. Run `ddev worktree-refresh` to copy again.

### A slow restore

DDEV stops waiting for the containers after `default_container_timeout`. That setting is 120
seconds by default. A snapshot of several hundred megabytes takes longer to restore on a busy
machine. `ddev start` then gives up while the restore still runs.

The add-on asks Docker for the database container's health. When that container still runs, the
add-on waits up to 600 seconds for it. Then it starts the project once more, without
`--seed-snapshot` and without `--reset-database`. The build and the post-copy command run as usual.

The add-on waits only on a start that seeds a snapshot. DDEV reports a restoring database as
unhealthy, so a database that is broken for another reason looks the same. Every other failure
stays fast.

The wait holds the start lock. Another worktree that starts at the same time queues behind it.

When the wait runs out, the command fails and names `ddev worktree-refresh`. Use that command, not
`ddev worktree-provision --force`. A rerun of provision copies no database while the worktree
already has one, so it skips the build and the post-copy command.

## Seed snapshots

`--db=primary` writes `rd-worktree-seed-<timestamp>-<type>_<version>` into the **main checkout's**
`.ddev/db_snapshots`. Only the newest is kept, so copies do not fill the disk.

`ddev worktree-archive` deletes the seed its worktree used. This matters: the seed lives in the main
checkout, so it outlives the worktree, and each one is a full copy of the database.

`latest` only reuses a snapshot whose filename matches the worktree's own database type and
version, so a MySQL 8.4 worktree never restores a MariaDB snapshot. It prefers a
`rd-worktree-seed-*` snapshot over a newer one you took by hand, such as one saved before a risky
migration.

## Refreshing a stale copy

A worktree that lives for days falls behind. Run this in the worktree:

```bash
ddev worktree-refresh                       # a new copy of the main checkout
ddev worktree-refresh --db=latest           # the last copy a worktree took
ddev worktree-refresh --db=dump.sql.gz      # import a dump
```

`refresh` keeps the worktree's DDEV project and its other volumes, such as a search index, which
`ddev delete` would remove. It does not keep the old database, so it asks first. Pass `--yes` when
no one is at the terminal. `ddev worktree-info` shows when the database was created.
