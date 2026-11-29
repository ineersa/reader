#!/usr/bin/env bash
# task-workflow cleanup hook; cwd is the primary checkout. Runs on cancellation
# and before completion validation. Removes only the Docker Compose project this
# task owns. Never removes Git worktrees (the extension does) and never touches
# the primary `reader` stack or another task's stack.
set -euo pipefail
: "${HATFIELD_PROJECT_ROOT:?}" "${HATFIELD_TASK_NUMBER:?}"
export PATH="$HOME/.local/bin:$PATH"
cd -- "$HATFIELD_PROJECT_ROOT"

# A never-started TODO task provisioned nothing, so there is nothing owned to remove.
if [[ -z "${HATFIELD_TASK_WORKTREE:-}" && "${HATFIELD_TASK_SETUP_ATTEMPTED:-}" == "0" ]]; then
    printf 'No task workspace was provisioned; nothing to clean.\n'
    exit 0
fi

# Same naming as dev_compose_environment() in .castor/helpers.php; computed here
# because cleanup also has to work once the task checkout is gone.
project="reader-task-${HATFIELD_TASK_NUMBER}"
if [[ "$project" == "reader" ]]; then
    printf 'Refusing to clean the primary Compose project.\n' >&2
    exit 1
fi

# 1. Containers and networks: the project's stack-down task, scoped to the task
#    project. Prefer the task checkout's compose files while it still exists,
#    because a task may have changed them; the primary files work once it is gone.
if [[ -n "${HATFIELD_TASK_WORKTREE:-}" && -d "$HATFIELD_TASK_WORKTREE" ]]; then
    (cd -- "$HATFIELD_TASK_WORKTREE" && COMPOSE_PROJECT_NAME="$project" castor dev:prune)
else
    COMPOSE_PROJECT_NAME="$project" castor dev:prune
fi

# 2. Volumes and the built image are per project; Compose labels identify exactly
#    what this task owns. Both steps are no-ops once the resources are gone.
volumes="$(docker volume ls -q --filter "label=com.docker.compose.project=$project")"
if [[ -n "$volumes" ]]; then
    printf '%s\n' "$volumes" | xargs -r docker volume rm
fi
images="$(docker images -q --filter "label=com.docker.compose.project=$project" | sort -u)"
if [[ -n "$images" ]]; then
    printf '%s\n' "$images" | xargs -r docker image rm
fi

printf 'Removed Compose project %s.\n' "$project"
