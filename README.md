[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![tests](https://github.com/ausy-kimkennof/ddev-rd-worktrees/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/ausy-kimkennof/ddev-rd-worktrees)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/commits)
[![release](https://img.shields.io/github/v/release/ausy-kimkennof/ddev-rd-worktrees)](https://github.com/ausy-kimkennof/ddev-rd-worktrees/releases/latest)

# DDEV Rd Worktrees

## Overview

This add-on integrates Rd Worktrees into your [DDEV](https://ddev.com/) project.

## Installation

```bash
ddev add-on get ausy-kimkennof/ddev-rd-worktrees
ddev restart
```

After installation, make sure to commit the `.ddev` directory to version control.

## Usage

| Command | Description |
| ------- | ----------- |
| `ddev describe` | View service status and used ports for Rd Worktrees |
| `ddev logs -s rd-worktrees` | Check Rd Worktrees logs |
| `ddev ssh -s rd-worktrees` | Open a shell in the Rd Worktrees container |

## Advanced Customization

To change the Docker image:

```bash
ddev dotenv set .ddev/.env.rd-worktrees --rd-worktrees-docker-image="ddev/ddev-utilities:latest"
ddev add-on get ausy-kimkennof/ddev-rd-worktrees
ddev restart
```

Make sure to commit the `.ddev/.env.rd-worktrees` file to version control.

All customization options (use with caution):

| Variable | Flag | Default |
| -------- | ---- | ------- |
| `RD_WORKTREES_DOCKER_IMAGE` | `--rd-worktrees-docker-image` | `ddev/ddev-utilities:latest` |

## Credits

**Contributed and maintained by [@ausy-kimkennof](https://github.com/ausy-kimkennof)**
