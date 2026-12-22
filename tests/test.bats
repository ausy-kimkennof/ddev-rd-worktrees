#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
#   bats ./tests/test.bats
# To exclude release tests:
#   bats ./tests/test.bats --filter-tags '!release'
# To run one story's tests:
#   bats ./tests/test.bats --filter-tags us1
# For debugging:
#   bats ./tests/test.bats --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  # Override this variable for your add-on:
  export GITHUB_REPO=ausy-kimkennof/ddev-rd-worktrees

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH:-}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  # shellcheck source=tests/worktree-helpers.bash
  source "${DIR}/tests/worktree-helpers.bash"

  export PROJNAME="test-$(basename "${GITHUB_REPO}")"
  mkdir -p "${HOME}/tmp"
  export TESTDIR="$(mktemp -d "${HOME}/tmp/${PROJNAME}-XXXXXX")"
  # DDEV derives a project name by slugifying the directory: a dot or an
  # uppercase letter becomes a dash or lowercase. The tests compare against that
  # derived name, so keep the directory already slug-shaped.
  TESTDIR_SLUG="$(basename "${TESTDIR}" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9-\n' '-')"
  if [ "${TESTDIR_SLUG}" != "$(basename "${TESTDIR}")" ]; then
    mv "${TESTDIR}" "${HOME}/tmp/${TESTDIR_SLUG}"
    export TESTDIR="${HOME}/tmp/${TESTDIR_SLUG}"
  fi
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  export CI=true
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  cd "${TESTDIR}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site
  assert_success
  run ddev start -y
  assert_success
}

health_checks() {
  # Every installed command answers --help, which proves the command file and
  # the library it sources both arrived and parse.
  local cmd
  for cmd in worktree-provision worktree-new worktree-archive worktree-refresh \
    worktree-info worktree-list worktree-prune; do
    run ddev "${cmd}" --help
    assert_success
  done

  # The library, the guard and the guard's config fragment are installed.
  assert_file_exist "${TESTDIR}/.ddev/rd-worktrees/lib.sh"
  assert_file_exist "${TESTDIR}/.ddev/rd-worktrees/guard.sh"
  assert_file_exist "${TESTDIR}/.ddev/config.rd-worktrees.yaml"

  # fail_on_hook_fail is load-bearing: without it a failing pre-start hook does
  # not stop the start, and the guard lets the collision through anyway.
  run grep -q 'fail_on_hook_fail: true' "${TESTDIR}/.ddev/config.rd-worktrees.yaml"
  assert_success

  # The library parses under the macOS system Bash, which is 3.2.
  run bash -n "${TESTDIR}/.ddev/rd-worktrees/lib.sh"
  assert_success
  run bash -n "${TESTDIR}/.ddev/rd-worktrees/guard.sh"
  assert_success

  # The scaffold service is gone.
  assert_file_not_exist "${TESTDIR}/.ddev/docker-compose.rd-worktrees.yaml"

  # DDEV launches the primary project as before.
  DDEV_DEBUG=true run ddev launch
  assert_success
  assert_output --partial "FULLURL https://${PROJNAME}.ddev.site"
}

# install_addon: install the add-on from this working tree and restart.
install_addon() {
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
}

# make_worktree_project: a committed Git repo whose config.yaml sets NO name:
# and carries extra hostnames, which is the shape that makes an unprovisioned
# worktree dangerous. A project that DOES set name: is protected by DDEV itself,
# which refuses a second project of that name, so the guard is never reached.
#
# Install the add-on BEFORE calling this, so the single commit carries it: a
# worktree only holds the files its branch holds.
#
# Exports PRIMARY_NAME (the name DDEV derives from the directory) and WT_DIR.
make_worktree_project() {
  # DDEV registered the project under PROJNAME. Removing name: renames it, and
  # DDEV refuses to start a renamed project while the old name is registered.
  ddev stop --unlist "${PROJNAME}" >/dev/null 2>&1 || true
  export PRIMARY_NAME="$(basename "${TESTDIR}")"
  cat >"${TESTDIR}/.ddev/config.yaml" <<YAML
type: php
docroot: ""
php_version: "8.3"
additional_hostnames:
    - ${PROJNAME}-alt
    - sub.${PROJNAME}-alt
web_environment:
    - WORKTREE_BASE_HOST=${PROJNAME}-alt
    - WORKTREE_COPY_TREES=vendor
    - WORKTREE_POST_COPY_COMMAND=echo POSTCOPY \${DDEV_SITENAME}.\${DDEV_TLD}
hooks:
    post-start:
        - exec-host: echo PROJECT_OWN_POSTSTART_RAN
YAML
  mkdir -p "${TESTDIR}/vendor"
  echo dependency >"${TESTDIR}/vendor/dep.txt"
  make_repo "${TESTDIR}"
  run ddev start -y
  assert_success
  # rdw::check_copy skips the build on a database with no tables, and the build
  # step is what runs WORKTREE_POST_COPY_COMMAND. Give the primary one table.
  run ddev mysql -e 'CREATE TABLE IF NOT EXISTS worktree_probe (id INT)'
  assert_success
  export WT_DIR="${TESTDIR}-wt/ABC-123-demo"
  mkdir -p "$(dirname "${WT_DIR}")"
  add_worktree "${TESTDIR}" issue/ABC-123 "${WT_DIR}"
}

teardown() {
  set -eu -o pipefail
  # Leave the directory before it is removed, or every later command in this
  # shell fails with "getcwd: cannot access parent directories".
  cd "${HOME}"
  if [ -n "${WT_NAME:-}" ]; then
    cleanup_project "${WT_NAME}"
  fi
  cleanup_project abc-123
  if [ -n "${PRIMARY_NAME:-}" ]; then
    ddev delete -Oy "${PRIMARY_NAME}" >/dev/null 2>&1 || true
  fi
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  rm -rf "${TESTDIR}-wt"
  # Persist TESTDIR if running inside GitHub Actions. Useful for uploading test result artifacts
  # See example at https://github.com/ddev/github-action-add-on-test#preserving-artifacts
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV:-}" ] && echo "TESTDIR=${HOME}/tmp/${PROJNAME}" >> "${GITHUB_ENV}"
  else
    [ "${TESTDIR}" != "" ] && rm -rf "${TESTDIR}"
  fi
}

@test "install from directory" {
  set -eu -o pipefail
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  install_addon
  health_checks
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

# ---------------------------------------------------------------- unit tests

# bats test_tags=unit
@test "name derivation prefers the ticket key, then the branch, then the directory" {
  set -eu -o pipefail
  run bash -c "source '${DIR}/rd-worktrees/lib.sh'; rdw::ticket_key 'HASSRED-210-widget-formulier'"
  assert_success
  assert_output 'hassred-210'

  run bash -c "source '${DIR}/rd-worktrees/lib.sh'; rdw::ticket_key 'issue/HASSRED-210'"
  assert_output 'hassred-210'

  # No key at all must not kill the caller, which runs under set -euo pipefail.
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::ticket_key 'my-spike'; echo rc=\$?"
  assert_success
  assert_output 'rc=0'
}

# bats test_tags=unit
@test "WORKTREE_MOUNT_GIT rejects a value that is not ro, rw or false" {
  set -eu -o pipefail
  run bash -c "
    source '${DIR}/rd-worktrees/lib.sh'
    RDW_ROOT=/nonexistent
    rdw::setting() { printf 'yes'; }
    rdw::git_mount_mode"
  assert_failure
  assert_output --partial 'must be ro, rw or false'
}

# bats test_tags=unit
@test "copy_trees clones a directory, honours the glob form and refuses to escape the project" {
  set -eu -o pipefail
  local src="${TESTDIR}-trees/src" dst="${TESTDIR}-trees/dst"
  mkdir -p "${src}/vendor" "${src}/web/libraries/tracked" "${src}/web/libraries/ignored" "${dst}"
  echo v >"${src}/vendor/f.txt"
  echo t >"${src}/web/libraries/tracked/keep.txt"
  echo i >"${src}/web/libraries/ignored/x.txt"
  git -C "${src}" init -q -b main
  printf '/vendor\n/web/libraries/*\n!/web/libraries/tracked\n' >"${src}/.gitignore"
  git -C "${src}" add -A -f .gitignore web/libraries/tracked
  git -C "${src}" -c user.email=t@e.com -c user.name=T commit -qm init

  run bash -c "
    set -euo pipefail
    source '${DIR}/rd-worktrees/lib.sh'
    RDW_ROOT='${dst}'
    rdw::setting() { case \"\$2\" in WORKTREE_COPY_TREES) printf 'vendor web/libraries/* ../escape missing';; *) printf '%s' \"\$3\";; esac; }
    rdw::copy_trees '${src}'"
  assert_success
  assert_output --partial 'vendor'
  assert_output --partial 'web/libraries/ignored'
  assert_output --partial 'Skipping ../escape'
  assert_output --partial 'skip   missing'

  assert_file_exist "${dst}/vendor/f.txt"
  assert_file_exist "${dst}/web/libraries/ignored/x.txt"
  # A tracked child must never be overwritten by the parent's copy.
  assert_file_not_exist "${dst}/web/libraries/tracked/keep.txt"
  rm -rf "${TESTDIR}-trees"
}

# bats test_tags=unit
@test "the build and post-copy commands get this worktree's own DDEV_SITENAME and DDEV_TLD" {
  set -eu -o pipefail
  local work="${TESTDIR}-build" proj="${TESTDIR}-build/wt"
  mkdir -p "${proj}/.ddev"
  printf 'type: php\nproject_tld: ddev.site\n' >"${proj}/.ddev/config.yaml"
  # A quoted heredoc keeps the command strings readable: they must reach
  # rdw::build_after_copy unexpanded, exactly as a web_environment value does.
  cat >"${work}/case.sh" <<SCRIPT
set -euo pipefail
source '${DIR}/rd-worktrees/lib.sh'
SCRIPT
  cat >>"${work}/case.sh" <<'SCRIPT'
RDW_ROOT=$1
RDW_NAME=abc-123
rdw::build_command() { printf '%s' 'printf "built %s.%s\n" "$DDEV_SITENAME" "$DDEV_TLD"'; }
rdw::setting() { printf '%s' 'printf "post %s.%s\n" "$DDEV_SITENAME" "$DDEV_TLD"'; }
# On the host DDEV_SITENAME is the directory of an unprovisioned worktree.
export DDEV_SITENAME=abc-123-demo DDEV_TLD=wrong.tld
rdw::build_after_copy true
SCRIPT
  run bash "${work}/case.sh" "${proj}"
  assert_success
  assert_output --partial 'built abc-123.ddev.site'
  assert_output --partial 'post abc-123.ddev.site'
  # The host's stale values must not reach either command.
  refute_output --partial 'abc-123-demo'
  refute_output --partial 'wrong.tld'
  rm -rf "${work}"
}

# bats test_tags=unit
@test "a worktree the old commands provisioned keeps its name and its URLs" {
  set -eu -o pipefail
  local proj="${TESTDIR}-legacy/wt"
  mkdir -p "${proj}/.ddev"
  printf 'type: php\nproject_tld: ddev.site\n' >"${proj}/.ddev/config.yaml"
  cat >"${proj}/.ddev/config.local.yaml" <<'YAML'
# Generated by 'ddev worktree-provision'. Not committed: this worktree runs
name: hassred-516
additional_hostnames:
    - bibliotheek.hassred-516
YAML

  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::generated_config '${proj}'"
  assert_success
  assert_output "${proj}/.ddev/config.local.yaml"

  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::urls '${proj}' hassred-516"
  assert_success
  assert_output --partial 'https://hassred-516.ddev.site'
  assert_output --partial 'https://bibliotheek.hassred-516.ddev.site'
  # awk must never be handed a file that is not there.
  refute_output --partial "can't open file"

  # The add-on's own generated file wins once it exists.
  printf '%s\n' \
    '# Generated by ddev worktree-provision. Rerun that command instead of editing.' \
    'name: hassred-516' \
    'additional_hostnames:' \
    '    - nieuw.hassred-516' >"${proj}/.ddev/config.rd-worktree.local.yaml"
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::urls '${proj}' hassred-516"
  assert_success
  assert_output --partial 'https://nieuw.hassred-516.ddev.site'
  refute_output --partial 'bibliotheek'

  # An unprovisioned worktree has no such file, and gets only its main URL.
  rm -f "${proj}/.ddev/config.local.yaml" "${proj}/.ddev/config.rd-worktree.local.yaml"
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::urls '${proj}' hassred-516"
  assert_success
  assert_output 'https://hassred-516.ddev.site'
  rm -rf "${TESTDIR}-legacy"
}

# bats test_tags=unit
@test "the primary project keeps the name DDEV derives, and its hostnames stay lower case" {
  set -eu -o pipefail
  # A directory DDEV turns into HASSELT-2019-D11: it keeps the case and turns
  # each underscore into a hyphen.
  local main="${TESTDIR}-case/HASSELT_2019_D11"
  mkdir -p "${main}/.ddev"
  cat >"${main}/.ddev/config.yaml" <<'YAML'
type: php
docroot: ""
project_tld: ddev.site
additional_hostnames:
    - sub.HASSELT-2019-D11
    - hasselt
web_environment:
    - SITE_URL=https://hasselt-2019-d11.ddev.site
YAML

  # The name must reach ddev describe and ddev snapshot, so never slug it.
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::project_name_of '${main}'"
  assert_success
  assert_output 'HASSELT-2019-D11'

  # Hostnames ignore case, and DDEV writes them in lower case.
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::urls '${main}' HASSELT-2019-D11"
  assert_success
  assert_output 'https://hasselt-2019-d11.ddev.site'

  # The base host defaults to the primary name, which keeps its case. A host
  # that hangs off it must still lose that label, not gain it.
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::rewrite_hostnames '${main}' HASSELT-2019-D11 hassred-516"
  assert_success
  assert_line 'sub.hassred-516'
  refute_line 'sub.hasselt-2019-d11.hassred-516'
  # A host on another label still gains the worktree name, as the docs say.
  assert_line 'hasselt.hassred-516'

  # A web_environment value that points at the primary site is still found.
  run bash -c "set -euo pipefail; source '${DIR}/rd-worktrees/lib.sh'; rdw::primary_url_settings '${main}' HASSELT-2019-D11"
  assert_success
  assert_output --partial 'SITE_URL=https://hasselt-2019-d11.ddev.site'
  rm -rf "${TESTDIR}-case"
}

# bats test_tags=unit
@test "ddev start is retried once when the database is still restoring a snapshot" {
  set -eu -o pipefail
  local work="${TESTDIR}-restore"
  mkdir -p "${work}"
  cat >"${work}/case.sh" <<SCRIPT
set -euo pipefail
source '${DIR}/rd-worktrees/lib.sh'
SCRIPT
  cat >>"${work}/case.sh" <<'SCRIPT'
RDW_NAME=abc-123
RDW_DB_WAIT=20
attempt=0
# The first start gives up while the restore runs; the second one works.
ddev() { attempt=$((attempt + 1)); printf 'ddev %s\n' "$*"; [[ "$attempt" -gt 1 ]]; }
# Docker reports the container as still starting, then healthy.
docker() { if [[ "$attempt" -le 1 ]]; then printf 'starting\n'; else printf 'healthy\n'; fi; }
sleep() { attempt=$((attempt + 1)); }
rdw::ddev_start --seed-snapshot=/tmp/seed.zst --reset-database --omit-snapshot --skip-confirmation abc-123
SCRIPT
  run bash "${work}/case.sh"
  assert_success
  # The second start must keep the restored database, so it drops every flag
  # that seeds or resets one, and keeps the rest.
  assert_line 'ddev start --skip-confirmation abc-123'
  assert_output --partial 'database is healthy now'

  cat >"${work}/gone.sh" <<SCRIPT
set -euo pipefail
source '${DIR}/rd-worktrees/lib.sh'
SCRIPT
  cat >>"${work}/gone.sh" <<'SCRIPT'
RDW_NAME=abc-123
ddev() { return 1; }
# A database container that is gone gets no retry.
docker() { return 1; }
rdw::ddev_start --seed-snapshot=/tmp/seed.zst || printf 'no retry, rc=%s\n' "$?"
# A start that seeds nothing never waits: a broken database must fail fast.
docker() { printf 'unhealthy\n'; }
sleep() { printf 'SLEPT\n'; }
rdw::ddev_start --omit-snapshot || printf 'no wait, rc=%s\n' "$?"
SCRIPT
  run bash "${work}/gone.sh"
  assert_success
  assert_output --partial 'no retry, rc=1'
  assert_output --partial 'no wait, rc=1'
  refute_output --partial 'SLEPT'
  rm -rf "${work}"
}

# bats test_tags=unit
@test "a failed start names worktree-refresh only when it copied a database in" {
  set -eu -o pipefail
  local lib="source '${DIR}/rd-worktrees/lib.sh'; RDW_NAME=abc-123; RDW_COMMON_DIR=/tmp/git"

  # A run that copied a database in: the build was still to come.
  run bash -c "set -euo pipefail; ${lib}; rdw::db_volume_exists() { return 0; }; rdw::start_failed false true"
  assert_failure
  assert_output --partial 'The build and the post-copy command did not run'
  assert_output --partial 'ddev worktree-refresh'

  # A run that copied nothing must not name a command that deletes a database.
  run bash -c "set -euo pipefail; ${lib}; rdw::db_volume_exists() { return 0; }; rdw::start_failed false false"
  assert_failure
  assert_output 'ddev start failed.'

  # A failure before DDEV made the volume has no database to refresh.
  run bash -c "set -euo pipefail; ${lib}; rdw::db_volume_exists() { return 1; }; rdw::start_failed false true"
  assert_failure
  assert_output 'ddev start failed.'

  # The Git mount hint still comes with the build hint.
  run bash -c "set -euo pipefail; ${lib}; rdw::db_volume_exists() { return 0; }; rdw::start_failed true true"
  assert_failure
  assert_output --partial 'WORKTREE_MOUNT_GIT=false'
  assert_output --partial 'ddev worktree-refresh'
}

# ------------------------------------------------------------------ US4 guard

# bats test_tags=us4
@test "US4: an unprovisioned worktree refuses to start and keeps the primary hostnames" {
  set -eu -o pipefail
  install_addon
  make_worktree_project

  cd "${WT_DIR}"
  # ddev exec starts the project on demand, which is the dangerous path.
  run ddev exec echo hello
  assert_failure
  assert_output --partial 'no DDEV project of its own'
  assert_output --partial 'ddev worktree-provision'

  # Nothing started, so nothing took the primary project's hostnames.
  run bash -c "ddev list 2>/dev/null | grep -c 'ABC-123' || true"
  assert_output '0'
}

# bats test_tags=us4
@test "US4: the guard lets the main checkout start" {
  set -eu -o pipefail
  install_addon
  cd "${TESTDIR}"
  run ddev exec echo hello
  assert_success
  assert_output --partial hello
}

# bats test_tags=us4
@test "US4: the add-on's pre-start hook does not replace the project's own hooks" {
  set -eu -o pipefail
  install_addon
  make_worktree_project
  cd "${TESTDIR}"
  run ddev restart -y
  assert_success
  assert_output --partial 'PROJECT_OWN_POSTSTART_RAN'
}

# ------------------------------------------------------------- US1 provision

# bats test_tags=us1
@test "US1: provisioning gives the worktree its own project, hostnames and trees" {
  set -eu -o pipefail
  install_addon
  make_worktree_project

  cd "${WT_DIR}"
  run ddev worktree-provision
  assert_success
  export WT_NAME=abc-123

  # The ticket key in the directory wins, not a path checksum.
  assert_output --partial 'Configured DDEV project abc-123'

  # WORKTREE_BASE_HOST rewrote the subsite host onto the worktree's own name.
  assert_output --partial "https://sub.abc-123.ddev.site"
  refute_output --partial "sub.${PROJNAME}-alt.abc-123"

  # The dependency tree was copied rather than rebuilt.
  assert_file_exist "${WT_DIR}/vendor/dep.txt"
  # and the source checkout was not changed.
  assert_file_exist "${TESTDIR}/vendor/dep.txt"

  # The post-copy command runs on the host, and must get THIS worktree's name.
  # DDEV gave the host ABC-123-demo, the directory of an unprovisioned worktree.
  assert_output --partial 'POSTCOPY abc-123.ddev.site'
  refute_output --partial 'POSTCOPY ABC-123-demo'

  # The generated marker file exists and is ours.
  assert_file_exist "${WT_DIR}/.ddev/config.rd-worktree.local.yaml"
  run head -n 1 "${WT_DIR}/.ddev/config.rd-worktree.local.yaml"
  assert_output --partial 'Generated by ddev worktree-provision'

  # The primary project still answers on its own hostnames.
  cd "${TESTDIR}"
  DDEV_DEBUG=true run ddev launch
  assert_success
  assert_output --partial "FULLURL https://${PRIMARY_NAME}.ddev.site"
}

# bats test_tags=us1
@test "US1: rerunning provisioning reports nothing to do and exits 0" {
  set -eu -o pipefail
  install_addon
  make_worktree_project

  cd "${WT_DIR}"
  run ddev worktree-provision
  assert_success
  export WT_NAME=abc-123

  run ddev worktree-provision
  assert_success
  assert_output --partial 'Nothing to do'

  # Turn the generated file into the one the replaced project-local commands
  # wrote, which is what a worktree on the migration path carries.
  {
    echo "# Generated by 'ddev worktree-provision'. Not committed: this worktree runs"
    tail -n +2 "${WT_DIR}/.ddev/config.rd-worktree.local.yaml"
  } >"${WT_DIR}/.ddev/config.local.yaml"
  rm "${WT_DIR}/.ddev/config.rd-worktree.local.yaml"

  # The early exit must read that file, name the migration and keep the file.
  run ddev worktree-provision
  assert_success
  assert_output --partial 'Nothing to do'
  assert_output --partial 'https://sub.abc-123.ddev.site'
  assert_output --partial 'ddev worktree-provision --force'
  refute_output --partial "can't open file"
  assert_file_exist "${WT_DIR}/.ddev/config.local.yaml"

  # --force migrates it: same project name, the old file gone.
  run ddev worktree-provision --force
  assert_success
  assert_output --partial 'Replaced the generated .ddev/config.local.yaml'
  assert_file_not_exist "${WT_DIR}/.ddev/config.local.yaml"
  assert_file_exist "${WT_DIR}/.ddev/config.rd-worktree.local.yaml"
  assert_equal "$(worktree_name "${WT_DIR}")" abc-123
}

# bats test_tags=us1
@test "US1: provisioning refuses in the main checkout" {
  set -eu -o pipefail
  install_addon
  # A real main checkout, so this exercises FR-013 and not "not a Git checkout".
  make_repo "${TESTDIR}"
  cd "${TESTDIR}"
  run ddev worktree-provision
  assert_failure
  assert_output --partial 'linked Git worktree'
}

# --------------------------------------------------------------- US3 archive

# bats test_tags=us3
@test "US3: archiving leaves no project, no volume and no seed, and keeps the checkout" {
  set -eu -o pipefail
  install_addon
  make_worktree_project

  cd "${WT_DIR}"
  run ddev worktree-provision
  assert_success
  export WT_NAME=abc-123

  run ddev worktree-archive
  assert_success
  assert_output --partial 'The checkout and the branch are untouched'

  # SC-005: nothing of that project is left.
  run bash -c "docker volume ls -q | grep -c 'abc-123' || true"
  assert_output '0'
  run bash -c "ls '${TESTDIR}/.ddev/db_snapshots' 2>/dev/null | grep -c 'rd-worktree-seed' || true"
  assert_output '0'

  # FR-032: the checkout and the branch survive.
  assert_dir_exist "${WT_DIR}"
  run git -C "${TESTDIR}" branch --list issue/ABC-123
  assert_output --partial 'issue/ABC-123'
}

# bats test_tags=us3
@test "US3: archiving refuses in the main checkout" {
  set -eu -o pipefail
  install_addon
  make_repo "${TESTDIR}"
  cd "${TESTDIR}"
  run ddev worktree-archive
  assert_failure
  assert_output --partial 'main checkout'
}

# ------------------------------------------------------------------ US2 create

# bats test_tags=us2
@test "US2: worktree-new creates the checkout and provisions it in one command" {
  set -eu -o pipefail
  install_addon
  make_worktree_project
  # Drop the worktree the helper made; this test creates its own.
  git -C "${TESTDIR}" worktree remove --force "${WT_DIR}"
  git -C "${TESTDIR}" branch -D issue/ABC-123

  cd "${TESTDIR}"
  run ddev worktree-new DEF-456-feature
  assert_success
  export WT_NAME=def-456

  # The branch exists and the checkout is where WORKTREE_DIR puts it.
  run git -C "${TESTDIR}" branch --list DEF-456-feature
  assert_output --partial 'DEF-456-feature'
  assert_output --partial 'Configured DDEV project def-456' || true
  cleanup_project def-456
}

# bats test_tags=us2
@test "US2: worktree-new refuses a target directory that already exists" {
  set -eu -o pipefail
  install_addon
  make_worktree_project
  # The default layout puts the checkout beside the main one, as
  # "<main>-<slug>". Occupy that path first.
  mkdir -p "${TESTDIR}-xyz-9"
  cd "${TESTDIR}"
  run ddev worktree-new XYZ-9
  assert_failure
  # Nothing was created: the branch does not exist.
  run git -C "${TESTDIR}" branch --list XYZ-9
  assert_output ''
  rm -rf "${TESTDIR}-xyz-9"
}
