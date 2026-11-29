#!/usr/bin/env bash
# task-workflow validate hook. cwd is the task worktree at review
# (HATFIELD_TASK_REASON=review) and the merged primary checkout at completion
# (HATFIELD_TASK_REASON=done).
#
# The gate runs the project's quality checks through Castor tasks, whose exit
# codes propagate failures. Mate is deliberately not used here: `mcp:tools:call`
# exits 0 even when PHPStan or PHPUnit report findings, so it cannot gate.
set -euo pipefail
: "${HATFIELD_PROJECT_ROOT:?}" "${HATFIELD_TASK_WORKTREE:?}" "${HATFIELD_TASK_REASON:?}"
export PATH="$HOME/.local/bin:$PATH"

case "$HATFIELD_TASK_REASON" in
    review)
        if [[ "$PWD" != "$HATFIELD_TASK_WORKTREE" ]]; then
            printf 'Expected cwd %s, got %s.\n' "$HATFIELD_TASK_WORKTREE" "$PWD" >&2
            exit 1
        fi
        source "$(dirname -- "${BASH_SOURCE[0]}")/env.sh"
        ;;
    done)
        if [[ "$PWD" != "$HATFIELD_PROJECT_ROOT" ]]; then
            printf 'Expected cwd %s, got %s.\n' "$HATFIELD_PROJECT_ROOT" "$PWD" >&2
            exit 1
        fi
        ;;
    *)
        printf 'Unsupported validation reason: %s\n' "$HATFIELD_TASK_REASON" >&2
        exit 1
        ;;
esac

# PHPStan and PHPUnit run inside the php container (castor dev:* use `docker compose exec`).
castor dev:up

# 1. Formatting. The fixer may rewrite files and the transition requires a clean
#    tree, so any change must be committed and the transition re-run. At
#    completion this means the merged base needs a follow-up task.
castor dev:cs-fix
if ! git diff --quiet || ! git diff --cached --quiet; then
    printf 'PHP CS Fixer changed tracked files; commit the formatter changes and re-run the transition.\n' >&2
    git --no-pager diff --stat >&2
    exit 1
fi

# 2. Static analysis.
castor dev:phpstan

# 3. Tests.
castor dev:test
