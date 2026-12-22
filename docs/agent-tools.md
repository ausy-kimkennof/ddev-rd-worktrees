# Agent tools

An agent tool, such as Orca, T3 or Conductor, creates a worktree per task and runs a coding agent in
it. The add-on needs no code for this: the tool calls two commands from its own hooks.

## Orca

`orca.yaml` at the repository root:

```yaml
version: 1
scripts:
  setup: ddev worktree-provision
  archive: ddev worktree-archive
```

Orca runs `archive` only with `orca worktree rm --run-hooks`. Without it the docker volumes outlive
the checkout, and the next worktree of that name reattaches a stale database.

## Any other tool

Setup, run in the new worktree:

```sh
ddev worktree-provision
```

Teardown, run before the tool deletes the checkout:

```sh
ddev worktree-archive || true
```

`|| true` keeps a failure, such as Docker not running, from stopping the tool.

## Why these two commands are safe in a hook

- **Neither prompts.** A hook has no terminal, so a prompt would hang the tool. `--yes` is accepted
  and ignored.
- **`worktree-provision` exits 0 when there is nothing to do.** A tool that re-runs its setup hook,
  or a doctor check that runs it again, does not fail.
- **`worktree-archive` exits 0 when the DDEV project is already gone.** It still removes leftover
  volumes.
- **`worktree-archive` never touches the checkout or the branch.** The tool stays in charge of
  those.
- **Parallel starts take turns.** A lock in DDEV's global directory serialises `ddev start`, so a
  tool can create several worktrees at once.

Have the agent wait for setup to finish wherever the tool allows it, so it does not work in a site
that is not running yet. Provisioning copies a database and can take minutes.

## Branches older than the add-on

A worktree only holds the files its branch holds. On a branch from before the add-on was committed,
`ddev worktree-provision` does not exist. Run the main checkout's copy, which Git can locate:

```sh
if [ -x .ddev/commands/host/worktree-provision ]; then
  ddev worktree-provision
else
  "$(dirname "$(git rev-parse --git-common-dir)")/.ddev/commands/host/worktree-provision"
fi
```

Either way the worktree takes its settings and local files from the main checkout, so it gets the
team's base host, copy list and build command.

## Tools with no teardown step

When a tool cannot run anything before it deletes a worktree, run `ddev worktree-archive` yourself
first. If a checkout goes without it, its DDEV project, database and volumes stay behind. From any
checkout of the repository:

```bash
ddev worktree-prune        # lists them, deletes nothing
ddev worktree-prune --yes  # deletes them
```

`prune` never runs by itself: a checkout on a drive that is not mounted looks gone too.

## Reading a worktree's state

```bash
ddev worktree-info --json
```

Gives the project name, status, URLs, and where the database came from and when. `database.source`
is one of `primary`, `latest`, `fresh`, `snapshot`, `dump`, `unknown` or `none`.

## One thing to check in the tool's configuration

The tool must create worktrees whose **directory name carries the ticket key**, or set the branch so
that it does. The project name is derived from the first ticket key in the directory name, else in
the branch name, else from the directory name itself. `HASSRED-210-widget-formulier` gives
`hassred-210`.

Two worktrees for one ticket derive the same name. The second one stops with the leftover volume
named, rather than attaching stale data.
