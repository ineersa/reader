# Task workflow hooks

Project-owned lifecycle adapters for the `task-workflow` extension
(`ineersa/hatfield-ext-task-workflow`). The extension invokes them; they are not
user-facing task runners. They delegate to the existing Castor tasks and never
merge PRs, update Workflow or remove Git worktrees.

## Resource model

Each task worktree (`../reader-worktrees/<id>-issue-<N>`, branch `task/issue-N`)
gets its own Docker Compose project and host ports. Castor owns that identity
(`dev_compose_environment()` in `.castor/helpers.php`) and applies it to every
`dev:*` task, and `compose.override.yaml` requires it, so nothing in a worktree
can silently reach the primary stack (`reader`, ports 8094/8494):

| Resource | Name |
| --- | --- |
| Compose project | `reader-task-<N>` |
| HTTP port | `18080 + N` |
| HTTPS / HTTP3 port | `28080 + N` |
| Image, volumes | default Compose naming for the project (`reader-task-<N>-php`, `reader-task-<N>_caddy_*`) |

`castor dev:compose-env` prints the identity of the current checkout.

`mate/mate-tool-call.sh` derives the identity the same way, so Mate works in a
worktree without any preparation. Other tools that call `docker compose` directly
need it exported first:

```bash
source .hatfield/task-hooks/env.sh
```

## Hooks

- **`setup.sh`** (`start`, cwd: task worktree): bootstraps `vendor/` from the
  primary checkout, then runs the first-time flow from `AGENTS.md`:
  `castor dev:setup` (build, up, Composer install) and `castor dev:bootstrap`.
  Safe to re-run; the first run builds the dev image cold.
- **`validate.sh`** (`review` in the task worktree, `done` in the merged primary):
  brings the stack up, then runs the `castor dev:quality` checks individually:
  `dev:cs-check` (dry-run), `dev:phpstan`, `dev:test`. The gate never writes to the
  checkout; exit codes propagate, so a failing check fails the transition.
- **`cleanup.sh`** (`cancel`, and before completion validation; cwd: primary):
  `castor dev:prune` scoped to the task project, then removes the project's
  labelled volumes and image. A never-started task is a no-op. Idempotent, and
  works after the worktree directory is gone.

## Why the gate uses Castor instead of Mate

`AGENTS.md` prefers Mate for interactive PHPStan/PHPUnit diagnostics. Mate's
`mcp:tools:call` returns exit code 0 whenever the tool produces a result, even
when it reports errors, so it cannot serve as a pass/fail gate. The Castor tasks
propagate the underlying exit codes.

## Notes

- `castor dev:up` stops containers of *other* Compose projects bound to the same
  ports (`stop_conflicting_dev_port_containers`). With the task ports this only
  affects genuine conflicts. At completion the primary uses its own 8094/8494, so other
  projects' template ports 8080/8443 are left alone.
- The first completion validation cold-builds the primary `reader-php` image if
  `castor dev:up` has never been run in the primary checkout.
