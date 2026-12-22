# Feature Specification: Worktree DDEV Environments

**Feature Branch**: `none` (no branch hook is registered; work continues on `main` until the user creates one)

**Created**: 2026-12-18

**Status**: Draft

**Input**: User description: "A DDEV add-on that gives each Git worktree of a company project its own DDEV project, database, hostnames and working Git-in-container, for Drupal and Symfony projects alike. Replace the project-local worktree commands in /Users/kimkennof/Sites/HASSELT_2019_D11/.ddev (worktree-new, worktree-provision, worktree-archive, scripts/worktree-lib.sh, scripts/guard-worktree.sh, scripts/write-env-local.sh, docker-compose.gitshared.yaml) with a reusable, project-agnostic add-on, informed by the public add-on fourkitchens/ddev-fire-worktrees (/Users/kimkennof/Downloads/ddev-fire-worktrees-main). Priority P1 = parity with the Hasselt behaviour: provision an existing worktree (the Orca setup-hook path), create a worktree with its branch, archive the environment without touching the checkout, and a pre-start guard that refuses an unprovisioned worktree. Later priorities = the fire extras: list, info, refresh, prune, pull-request checkout. Every Hasselt hardcoded value becomes a setting with a safe default: base ref, build command, dependency trees copied from the main checkout, extra docker volumes to delete, subsite/domain rewrite command, project-name derivation. No implementation detail in the spec, and no chosen command names or variable prefix: those need the user's decision."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Provision an existing worktree (Priority: P1)

An agent tool, such as Orca, creates a worktree of a project and runs a setup hook in it. The hook runs one add-on command. That command gives the worktree its own DDEV project, its own hostnames and its own copy of the main checkout's database, and leaves the primary project untouched. The developer or the agent then works in a running site.

**Why this priority**: This is the path that the company's agent tooling uses today. It is also the core of every other command: create calls it, and refresh repeats part of it. One command delivers value on its own, because a developer can create a worktree by hand and then run it.

**Independent Test**: Create a worktree by hand with `git worktree add`, run the provision command in it, and open the site. The main project keeps serving its own hostnames.

**Acceptance Scenarios**:

1. **Given** a new worktree with no DDEV identity of its own, **When** the developer runs the provision command in it, **Then** the worktree runs as a separate DDEV project, its site answers on a hostname of its own, and its database holds a copy of the main checkout's data.
2. **Given** a worktree that the provision command already provisioned, **When** the command runs again without a force option, **Then** it reports that nothing is to do and exits with status 0, so a tool that re-runs its setup hook does not fail.
3. **Given** the main checkout, **When** the developer runs the provision command there, **Then** the command refuses and names the create command instead.
4. **Given** a docker volume of an earlier worktree with the same derived name, **When** the provision command runs, **Then** it stops and names the leftover volume and the command that removes it, rather than attaching stale data.
5. **Given** a worktree whose project needs a build after a database copy, **When** provisioning ends, **Then** the configured build command has run, and the command prints the site URL.
6. **Given** a main checkout that holds built dependency directories, **When** provisioning runs, **Then** the configured directories are present in the worktree, the main checkout is unchanged, and a directory that the worktree already holds is kept.
7. **Given** a build command that fails and a setting that only warns, **When** provisioning ends, **Then** the command exits with status 0, the site runs, and the output names the command to run again.
8. **Given** a worktree on a branch that predates a setting, **When** provisioning runs, **Then** it takes that setting from the checkout that created the worktree, else from the main checkout.
9. **Given** two worktrees that no one has provisioned, **When** the provision command runs in both at the same time, **Then** both end with a running site, and neither reports a damaged environment.

---

### User Story 2 - Create a worktree and its environment in one command (Priority: P1)

A developer starts work on a ticket. One command creates the checkout for the branch and provisions its DDEV environment, so the developer gets a working site without a second step.

**Why this priority**: This is the daily entry point for developers who do not use an agent tool. It builds on Story 1 and adds only the checkout.

**Independent Test**: Run the create command with a branch name in a main checkout, and open the site that it prints.

**Acceptance Scenarios**:

1. **Given** a branch that exists locally, **When** the developer runs the create command with that branch, **Then** the command checks the branch out in a new worktree directory and provisions its environment.
2. **Given** a branch name that does not exist, **When** the developer runs the create command, **Then** the command creates the branch from the configured base reference and provisions its environment.
3. **Given** a target directory that already exists, **When** the developer runs the create command, **Then** the command stops before it changes anything.
4. **Given** a branch whose derived DDEV project name is too long for a hostname, **When** the developer runs the create command, **Then** the command stops before it creates the checkout, and it says why.

---

### User Story 3 - Archive the environment and keep the checkout (Priority: P1)

A developer, or an agent tool's archive hook, removes a worktree. One command deletes the worktree's DDEV project, its database, its service volumes and the seed data that the environment left in the main checkout. It never touches the checkout, the branch or the main project.

**Why this priority**: Without it, every removed worktree leaves docker volumes behind, and the next worktree with the same name attaches stale data. The failure is silent and expensive, so it ships with Story 1.

**Independent Test**: Provision a worktree, run the archive command in it, and confirm that no DDEV project, no database volume and no service volume of that name are left, while the checkout and the branch stay.

**Acceptance Scenarios**:

1. **Given** a provisioned worktree, **When** the developer runs the archive command in it, **Then** the DDEV project, its database volume and its configured extra volumes are gone, and the checkout and the branch remain.
2. **Given** the main checkout, **When** the developer runs the archive command there, **Then** the command refuses and deletes nothing.
3. **Given** a worktree whose DDEV project was already deleted, **When** the archive command runs, **Then** it reports the missing project, removes any leftover volumes and exits with status 0.
4. **Given** a seed artefact that provisioning left in the main checkout, **When** the archive command runs, **Then** it removes that artefact too.

---

### User Story 4 - Refuse an unprovisioned worktree (Priority: P1)

A developer, a script or an agent runs any DDEV command in a worktree that has no environment of its own. The project refuses to start and names the command that provisions it.

**Why this priority**: A committed project configuration carries the primary project's hostnames and no project name. Without the guard, a start in a worktree claims the primary project's hostnames, and the main site then answers from the wrong checkout. Commands such as `ddev exec` and `ddev drush` start a project on demand, so this happens without anyone typing `ddev start`.

**Independent Test**: Create a worktree by hand, run a DDEV command in it that starts the project, and read the refusal.

**Acceptance Scenarios**:

1. **Given** a worktree with no DDEV identity of its own, **When** any command starts the project there, **Then** the start stops with a message that names the provision command.
2. **Given** the main checkout, **When** a command starts the project, **Then** the guard allows it.
3. **Given** a provisioned worktree, **When** a command starts the project, **Then** the guard allows it.

---

### User Story 5 - Work with Git inside the web container (Priority: P2)

A tool inside the project's web container runs a Git command. A linked worktree's `.git` is a file that points at a path outside the worktree, which the container does not have, so every Git command there fails. The add-on makes Git work in the container.

**Why this priority**: The Hasselt project needs it, because its pre-commit tooling reads the staged diff inside the container. It is separable from Story 1: a worktree without it still serves the site. How far the access goes is open: read access covers the history and the status, write access also covers a commit from inside the container.

**Independent Test**: Provision a worktree, run a Git command inside the web container, and read the correct branch and status.

**Acceptance Scenarios**:

1. **Given** a provisioned worktree, **When** a Git read command runs inside the web container, **Then** it reports the worktree's branch and status.
2. **Given** a project in the main checkout, **When** a Git command runs inside the web container, **Then** it keeps working as before.
3. **Given** a setting that turns the Git mount off, **When** the worktree starts, **Then** the container has no Git metadata from the add-on, and the start succeeds.
4. **Given** the decision on FR-046, **When** a Git write command runs inside the web container, **Then** it either succeeds or fails with a message that names the host as the place to run it.

---

### User Story 6 - See every worktree and its state (Priority: P2)

A developer, or an agent that reads machine-readable output, lists every worktree of the repository with its branch, its DDEV project, its status and its URL, and reads the detail of one worktree.

**Why this priority**: It answers "which environments do I have, and which one is stale", which is the first question after several parallel branches exist. It changes nothing, so it carries no risk.

**Independent Test**: Provision two worktrees and run the list command from any checkout of the repository.

**Acceptance Scenarios**:

1. **Given** two provisioned worktrees, **When** the developer runs the list command, **Then** both appear with their branch, their DDEV project name, their run status and their URL.
2. **Given** a worktree, **When** the developer asks for its detail, **Then** the output names its URLs, the source of its database and the time of the copy.
3. **Given** an agent that calls the detail command with a machine-readable option, **When** the command runs, **Then** the output parses as structured data.

---

### User Story 7 - Replace a stale database (Priority: P2)

A worktree's database copy falls behind the main checkout. One command replaces it with a new copy and runs the build again, and it keeps the worktree's other volumes, such as a search index.

**Why this priority**: Without it, a developer deletes and recreates the whole worktree to get fresh data. It needs the database handling of Story 1 to exist first.

**Independent Test**: Provision a worktree, change data in the main checkout, refresh the worktree, and read the new data.

**Acceptance Scenarios**:

1. **Given** a provisioned worktree, **When** the developer runs the refresh command and confirms, **Then** the worktree's database is a new copy, and the build has run.
2. **Given** a worktree that was never provisioned, **When** the refresh command runs, **Then** it refuses and names the provision command.
3. **Given** a caller with no terminal, **When** the refresh command runs with a confirmation option, **Then** it needs no answer.
4. **Given** a database source other than the primary project, such as an empty database or a dump file, **When** the developer names it, **Then** the worktree's database comes from that source.

---

### User Story 8 - Clean up environments whose checkout is gone (Priority: P3)

A tool deletes a worktree without an archive step. One command finds the DDEV projects and volumes of removed worktrees, lists them, and deletes them on request.

**Why this priority**: It repairs what Story 3 prevents. It matters only when a tool skips the archive hook.

**Independent Test**: Provision a worktree, delete its checkout with a plain Git command, and run the clean-up command.

**Acceptance Scenarios**:

1. **Given** a DDEV project whose checkout is gone, **When** the developer runs the clean-up command, **Then** it lists the project and its volumes and deletes nothing.
2. **Given** the same state, **When** the developer runs the command with a confirmation option, **Then** the project and its volumes are gone.
3. **Given** a worktree that moved to another path, **When** the clean-up command runs, **Then** it keeps that worktree's environment.

---

### User Story 9 - Review a pull request in its own site (Priority: P3)

A reviewer creates a worktree from a pull request number, and gets a site that runs that pull request's code.

**Why this priority**: It is a convenience on top of Story 2, and it needs a code host integration that the other stories do not.

**Independent Test**: Run the create command with a pull request number and open the site.

**Acceptance Scenarios**:

1. **Given** a pull request number, **When** the developer runs the create command with it, **Then** the worktree holds that pull request's branch and its environment runs.
2. **Given** no access to the code host, **When** the command runs with a pull request number, **Then** it fails with a message that names the missing access.

---

### Edge Cases

- A derived DDEV project name is longer than a hostname label allows, or longer than the room that a host prefix leaves. The command stops before it creates anything.
- Two worktrees carry the same ticket reference, or two checkouts of one repository sit on one branch. The derived names must still differ, or the command must refuse.
- A worktree was provisioned by an earlier version of the add-on, under another name. A later command keeps that name instead of deriving a new one, so it deletes the right volumes.
- The primary project is stopped when a worktree asks for a copy of its database. The command starts it, or it stops with a message that names the step.
- The main checkout moved to another path. Commands that depend on the shared Git directory fail with a clear message and name the repair step.
- The host has no local copy of the dependency directories to copy, for example a fresh clone. The build step rebuilds them.
- Two worktrees start at the same time. Neither corrupts the other's state.
- The project is not a Drupal project, or it has no build command at all. The default behaviour still produces a running site.
- A command runs where no terminal can answer a prompt. Every destructive command has an option that skips the prompt.
- The add-on is installed next to another worktree add-on that defines the same command names. The installation says so.

## Requirements *(mandatory)*

### Functional Requirements

#### Environment isolation

- **FR-001**: The add-on MUST give each linked worktree its own DDEV project, its own database and its own hostnames, and it MUST leave the primary project unchanged.
- **FR-002**: The add-on MUST derive one DDEV project name per worktree, and every later command MUST read that same name rather than derive it again.
- **FR-003**: The add-on MUST check the derived name against the hostname length limit before it creates a checkout, a project or a volume, and it MUST stop with a message that names the limit.
- **FR-004**: The add-on MUST rewrite the project's extra hostnames for the worktree, so that no two DDEV projects claim one fully qualified domain name.
- **FR-005**: The add-on MUST write its per-worktree configuration to a file that the project does not commit, and it MUST NOT change any committed project file.
- **FR-006**: The add-on MUST refuse to overwrite a file at a generated path that it did not write.

#### Provisioning and removal

- **FR-007**: Users MUST be able to provision a worktree that already exists, through one command that an agent tool can call from a setup hook.
- **FR-008**: The provision command MUST be safe to run again. Without a force option it MUST exit with status 0 and change nothing when the worktree is already provisioned.
- **FR-009**: Users MUST be able to create a worktree and provision it in one command, for an existing branch or for a new branch from a configured base reference.
- **FR-010**: Users MUST be able to delete a worktree's DDEV environment through one command that leaves the checkout and the branch untouched.
- **FR-011**: The archive command MUST delete the worktree's database volume, the configured extra service volumes and any seed artefact that provisioning left in the main checkout.
- **FR-012**: Provisioning MUST refuse to continue when a docker volume of the derived name already exists, and it MUST name the volume and the command that removes it.
- **FR-013**: The provision command and the archive command MUST refuse to run in the main checkout.
- **FR-014**: The add-on MUST stop a start in a worktree that has no DDEV identity of its own, and the message MUST name the provision command.

#### Data and build

- **FR-015**: Provisioning MUST seed the worktree's database from the main checkout's database by default.
- **FR-016**: Users MUST be able to choose another database source, including an empty database and a dump file.
- **FR-017**: Provisioning MUST NOT replace the data of a worktree that already has a database.
- **FR-018**: Users MUST be able to replace a worktree's database with a new copy through one command that keeps the worktree's other volumes.
- **FR-019**: The add-on MUST run a configurable build command after it copies a database, and a user MUST be able to skip the build and read the command to run later.
- **FR-020**: The add-on MUST let the user decide whether a failed build fails the command or only warns, so that an agent tool can continue in a running site.

#### Configuration, not project knowledge

- **FR-021**: The add-on MUST hold no value that belongs to one project. Each of the following MUST be a setting with a default that works for a plain single-site project: the base reference for a new branch, the build command, the local files copied into a new worktree, the dependency directories copied from the main checkout, the extra docker volumes to delete, the command that rewrites site or domain records after a copy, the prefix or rule for the project name, the worktree directory location, and the host that the project's extra hostnames hang off.
- **FR-047**: The setting that names the dependency directories MUST accept two forms: a plain directory, copied whole; and a directory followed by a wildcard, which copies only the children that the main checkout ignores. A project whose ignore rules exclude a directory and then re-include some of its children needs the second form, because copying the parent would overwrite what the checkout already holds.
- **FR-022**: The add-on MUST read its settings from the project's committed configuration and from the user's local configuration, and the local value MUST win.
- **FR-023**: Settings MUST apply before the worktree's DDEV project exists.
- **FR-024**: A worktree whose branch predates a setting MUST take that setting from the checkout that created it, else from the main checkout.
- **FR-025**: The add-on MUST work for a project that is not Drupal, with no setting at all, up to the point where that project type has no build step to run.

#### Speed

- **FR-026**: Provisioning MUST be able to copy the configured dependency directories from the main checkout, so that a new worktree does not rebuild every dependency from nothing.
- **FR-027**: Copying a dependency directory MUST NOT overwrite a directory that the worktree already has, and it MUST NOT change the main checkout.
- **FR-028**: When the fast copy is not available on the host, the add-on MUST fall back to a plain copy, or skip the directory and let the build step rebuild it.

#### Git in the container

- **FR-029**: The add-on MUST make Git read commands work inside the project's web container for a linked worktree.
- **FR-030**: Users MUST be able to turn the Git mount off through a setting, and the worktree MUST still start.
- **FR-046**: The setting that controls the Git mount MUST accept three values: read-only access, read-write access, and off. Read-only MUST be the default, because a prune inside the container would otherwise delete the metadata of every other worktree. Read-write MUST stay available, because a tool that commits inside the container needs it. _(Decided by the user on 2026-12-21.)_

#### Safety and reporting

- **FR-031**: The refresh command and the clean-up command MUST ask for confirmation, and both MUST offer an option that skips the prompt for a caller with no terminal. The archive command MUST NOT prompt, because an agent tool calls it from an archive hook with no terminal.
- **FR-032**: The add-on MUST NOT delete a Git branch.
- **FR-033**: Parallel provisioning of two worktrees MUST NOT corrupt either environment.
- **FR-034**: Each command MUST print the URL of the site, the project name it used, and the next command to run.
- **FR-035**: Each command MUST accept a help option that describes its arguments.

#### Inventory

- **FR-036**: Users MUST be able to list every worktree of the repository with its branch, its DDEV project, its status and its URL.
- **FR-037**: Users MUST be able to read one worktree's detail, including where its database came from and when, in human-readable and in machine-readable form.
- **FR-038**: Users MUST be able to find and delete DDEV projects and volumes whose checkout is gone, with the listing and the deletion as separate steps.
- **FR-039**: Users MUST be able to create a worktree for a pull request by its number.

#### Delivery

- **FR-040**: Installation MUST copy the add-on's commands into the project, and the add-on MUST state that the project commits them, because a new worktree holds only the files that its branch holds.
- **FR-041**: The add-on MUST state the minimum DDEV version that its behaviour needs, and MUST raise that version in the same change that adds a feature which needs a newer one.
- **FR-042**: Installation MUST warn when the project already holds commands of the same name, including a project's own earlier worktree commands.
- **FR-043**: The add-on MUST document a migration path for a project that replaces its own worktree commands, including what happens to worktrees that those commands created.
- **FR-044**: The commands MUST carry no name prefix, and the settings MUST share one common name prefix. Because the command names are the ones the reference project already uses, installation MUST warn about each command file of that name the project already holds, as FR-042 states. _(Decided by the user on 2026-12-21.)_
- **FR-045**: The project name derivation MUST prefer a ticket key, and MUST fall back to the worktree directory. In order: the name already recorded for this worktree, the name an earlier tool recorded, the first ticket key in the directory name, the first ticket key in the branch name, then the directory name. The ticket key comes before the branch so that two worktrees on one branch still differ. _(Decided by the user on 2026-12-21.)_

### Key Entities

- **Main checkout**: The repository's original working tree. It owns the shared Git directory and the primary project, and it is the default source of the database and of the dependency directories.
- **Source checkout**: The checkout that ran the create command, else the main checkout. It supplies the local files and the settings that the new worktree lacks.
- **Worktree environment**: One linked worktree plus its DDEV project, its database, its hostnames, its volumes and its generated configuration. It carries a stable name and a record of where its database came from and when.
- **Setting**: One named value with a default, read from the project's configuration and from the user's local configuration. It is the only place where project-specific knowledge lives.
- **Seed artefact**: The copy of the main checkout's database that provisioning creates, which the archive step removes.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A developer creates a worktree with a running site and a copy of the main database in one command, with no manual edit of any file.
- **SC-002**: The Hasselt project removes its own worktree commands and scripts, and keeps every behaviour it has today, with settings only.
- **SC-003**: A second project of another type, such as Symfony, uses the add-on with no change to the add-on's code.
- **SC-004**: Provisioning a worktree of a large project takes less time than a full dependency build of that project, measured on the Hasselt project.
- **SC-005**: Removing a worktree through the documented path leaves no DDEV project, no database volume and no service volume behind, verified by a volume listing.
- **SC-006**: A start in an unprovisioned worktree never serves the primary project's hostnames, in 100 percent of attempts.
- **SC-007**: An agent tool runs the setup hook and the archive hook with no terminal, and neither prompts.
- **SC-008**: Two worktrees provisioned at the same time both end with a working site.
- **SC-009**: The add-on's tests install it and assert the behaviour of each command, on the supported operating systems and DDEV versions.

## Assumptions

- The target users are the company's developers and the agent tools that they run. Both call the same commands.
- The add-on targets macOS and Linux hosts, as the public add-on does. Windows is out of scope for the first version.
- The first supported project types are Drupal and Symfony. The default behaviour of a project with no build step still produces a running site.
- The worktree directory lives outside the main checkout, under a per-project directory in the user's home directory, as the Hasselt commands do. The location is a setting, so a team that keeps worktrees beside the checkout can change it.
- The minimum DDEV version stays at least `>= v1.25.4`, which the repository already states.
- The project commits the installed commands, because a new worktree holds only the files of its branch.
- Agent tool integration needs no code in the add-on: the tool calls the provision command and the archive command from its own hooks.
- Yesterday's comparison of the two implementations is not in this session's context, and no memory file holds it. The requirements above come from the files in the two checkouts, read on 2026-12-18, not from that comparison.
- The public add-on `fourkitchens/ddev-fire-worktrees` carries an Apache License 2.0. Whether this project reuses its code or writes its own is an implementation decision, not a requirement.
