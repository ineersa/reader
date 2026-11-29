#!/usr/bin/env bash
# Shared by the task-workflow hooks and by agents working inside a task worktree.
# Source it (`source .hatfield/task-hooks/env.sh`); never execute it.
#
# Every task worktree gets its own Docker Compose project and host ports so it
# never shares containers with the primary `reader` stack or with another task.
# Ownership is derived from the issue number only, so setup, validation and
# cleanup agree without extra state.

export PATH="$HOME/.local/bin:$PATH"

_task_number="${HATFIELD_TASK_NUMBER:-}"
if [[ -z "$_task_number" ]]; then
    # Interactive use inside a task worktree: the `task/issue-N` branch names the task.
    _task_number="$(git branch --show-current 2>/dev/null | sed -nE 's#^task/issue-([0-9]+)$#\1#p')"
fi
if ! [[ "$_task_number" =~ ^[0-9]+$ && "$_task_number" -ge 1 && "$_task_number" -le 900 ]]; then
    printf 'No usable task identity: set HATFIELD_TASK_NUMBER (1-900) or run from a task/issue-N checkout.\n' >&2
    return 1
fi

export TASK_COMPOSE_PROJECT="reader-task-${_task_number}"
export COMPOSE_PROJECT_NAME="$TASK_COMPOSE_PROJECT"
# Disjoint ranges keep HTTP and HTTPS ports of different tasks from colliding.
export HTTP_PORT=$((18080 + _task_number))
export HTTPS_PORT=$((19080 + _task_number))
export HTTP3_PORT="$HTTPS_PORT"
unset _task_number
