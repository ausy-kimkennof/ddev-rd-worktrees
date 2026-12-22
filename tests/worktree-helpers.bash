#!/usr/bin/env bash
# Fixture helpers for the worktree tests.
#
# Every worktree behaviour needs a real Git repository with a real linked
# worktree. A plain DDEV project is not enough: the commands tell a worktree
# from a main checkout by comparing `git rev-parse --git-dir` with
# `--git-common-dir`, and those are equal outside a linked worktree.

# make_repo DIR: turn the DDEV project at DIR into a committed Git repository.
make_repo() {
  git -C "$1" init -q -b main
  cat >"$1/.gitignore" <<'IGNORE'
/.ddev/config.local.yaml
/.ddev/config.rd-worktree.local.yaml
/.ddev/docker-compose.rd-worktree-git.yaml
/.ddev/rd-worktree-git
/.ddev/worktree-provision.log
/vendor
/node_modules
IGNORE
  git -C "$1" add -A
  git -C "$1" -c user.email=test@example.com -c user.name=Test commit -qm "Initial commit"
}

# add_worktree DIR BRANCH PATH: create a linked worktree of DIR at PATH.
add_worktree() {
  git -C "$1" worktree add -q -b "$2" "$3" main
}

# worktree_name PATH: the DDEV project name recorded for the worktree at PATH.
worktree_name() {
  sed -nE 's/^name:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' \
    "$1/.ddev/config.rd-worktree.local.yaml" 2>/dev/null | head -n 1
}

# project_volumes NAME: every docker volume Compose made for project NAME.
project_volumes() {
  docker volume ls -q --filter "label=com.docker.compose.project=ddev-$1" 2>/dev/null || true
}

# cleanup_project NAME: delete project NAME and every volume it left.
cleanup_project() {
  [ -n "$1" ] || return 0
  ddev delete -Oy "$1" >/dev/null 2>&1 || true
  local v
  for v in $(project_volumes "$1") "$1-mariadb" "ddev-$1-snapshots"; do
    docker volume rm "$v" >/dev/null 2>&1 || true
  done
}
