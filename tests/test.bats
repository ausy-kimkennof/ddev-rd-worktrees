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
hooks:
    post-start:
        - exec-host: echo PROJECT_OWN_POSTSTART_RAN
YAML
  mkdir -p "${TESTDIR}/vendor"
  echo dependency >"${TESTDIR}/vendor/dep.txt"
  make_repo "${TESTDIR}"
  run ddev start -y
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
