#!/usr/bin/env bash
# task-workflow setup hook (HATFIELD_TASK_REASON=start); cwd is the task worktree.
# Provisions the task's own Compose stack through the project's Castor tasks.
set -euo pipefail
: "${HATFIELD_PROJECT_ROOT:?}" "${HATFIELD_TASK_WORKTREE:?}"
cd -- "$HATFIELD_TASK_WORKTREE"
if [[ "$PWD" == "$HATFIELD_PROJECT_ROOT" ]]; then
    printf 'Refusing to set up the primary checkout as a task workspace.\n' >&2
    exit 1
fi
source "$(dirname -- "${BASH_SOURCE[0]}")/env.sh"

# Bootstrap vendor/ from the primary checkout (fast, offline). The Composer run
# inside dev:setup then reconciles it against this worktree's composer.lock.
if [[ -L vendor ]]; then
    printf 'Refusing a symlinked vendor/ in the task workspace.\n' >&2
    exit 1
fi
if [[ ! -d vendor && -d "$HATFIELD_PROJECT_ROOT/vendor" ]]; then
    mkdir -p -- vendor
    cp -a -- "$HATFIELD_PROJECT_ROOT/vendor/." vendor/
fi

# First-time flow from AGENTS.md: dev:setup (build, up, composer install), then dev:bootstrap.
castor dev:setup
castor dev:bootstrap

printf 'Task stack %s ready: http://localhost:%s (https: %s)\n' "$COMPOSE_PROJECT_NAME" "$HTTP_PORT" "$HTTPS_PORT"
