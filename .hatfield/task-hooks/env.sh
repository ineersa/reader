#!/usr/bin/env bash
# Shared by the task-workflow hooks and by agents working inside a task worktree.
# Source it (`source .hatfield/task-hooks/env.sh`); never execute it.
#
# Castor owns the Docker Compose identity of a checkout (dev_compose_environment()
# in .castor/helpers.php): a task worktree on `task/issue-N` gets its own Compose
# project and host ports, so it never shares containers with the primary `reader`
# stack or another task. `castor dev:*` tasks apply it themselves; this file exports
# it for tools that call `docker compose` directly, such as mate/mate-tool-call.sh.

export PATH="$HOME/.local/bin:$PATH"

# Only the assignment lines are evaluated, so Castor's own chatter (e.g. its update
# notice, which it prints on stdout) can never reach eval.
# Prints nothing in the primary checkout, so the check below keeps task identity out of it.
_raw="$(castor dev:compose-env)"; _status=$?
if [[ "$_status" -ne 0 ]]; then
    printf 'castor dev:compose-env failed (exit %s):\n%s\n' "$_status" "$_raw" >&2
    return 1
fi
eval "$(printf '%s\n' "$_raw" | grep '^export ' || true)"
unset _raw _status
if [[ "${COMPOSE_PROJECT_NAME:-}" != reader-task-* ]]; then
    printf 'Not a task checkout: the Compose identity is only exported inside a task/issue-N worktree.\n' >&2
    return 1
fi
export TASK_COMPOSE_PROJECT="$COMPOSE_PROJECT_NAME"
