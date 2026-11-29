<?php

declare(strict_types=1);

namespace CastorTasks;

use function Castor\capture;
use function Castor\context;
use function Castor\run;

const DEV_COMPOSE = 'docker compose';
const PROD_COMPOSE = 'docker compose -f compose.yaml -f compose.prod.yaml';
const PHP_SERVICE = 'php';

/**
 * Docker Compose identity of the current checkout, as environment for `docker compose`.
 *
 * Every checkout gets a project of its own, so none can share containers with another:
 * the primary is `reader`, task worktrees (branch `task/issue-N`) are `reader-task-N`
 * with their own host ports, and any other worktree gets a name derived from its path.
 * Variables already present in the environment win, so hooks and shells can override.
 * `compose.override.yaml` requires the identity, so raw `docker compose` calls must
 * export it (`castor dev:compose-env` prints this checkout's value).
 *
 * @return array<string, string>
 */
function dev_compose_environment(): array
{
    $environment = [];
    foreach (['COMPOSE_PROJECT_NAME', 'HTTP_PORT', 'HTTPS_PORT', 'HTTP3_PORT'] as $name) {
        $value = getenv($name);
        if (false !== $value && '' !== $value) {
            $environment[$name] = $value;
        }
    }
    $issue = dev_task_issue();
    if (null === $issue) {
        return $environment + ['COMPOSE_PROJECT_NAME' => dev_checkout_project()];
    }

    return $environment + [
        'COMPOSE_PROJECT_NAME' => 'reader-task-'.$issue,
        // Disjoint ranges keep HTTP and HTTPS ports of different tasks from colliding.
        'HTTP_PORT' => (string) (18080 + $issue),
        'HTTPS_PORT' => (string) (28080 + $issue),
        'HTTP3_PORT' => (string) (28080 + $issue),
    ];
}

/** Compose project of a checkout that is not a task worktree. */
function dev_checkout_project(): string
{
    $root = (string) realpath(\dirname(__DIR__));
    $context = context()->withAllowFailure();
    // A linked worktree has its own git dir inside the common dir; the primary's is the common dir.
    $gitDir = trim(capture(['git', 'rev-parse', '--absolute-git-dir'], context: $context));
    $commonDir = trim(capture(['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'], context: $context));
    if ('' === $gitDir || '' === $commonDir || realpath($gitDir) === realpath($commonDir)) {
        return 'reader';
    }
    $slug = substr(trim((string) preg_replace('{[^a-z0-9]+}', '-', strtolower(basename($root))), '-'), 0, 24);

    return 'reader-'.$slug.'-'.substr(hash('sha256', $root), 0, 8);
}

/** Issue number of a task worktree (`task/issue-N` branch); null in the primary checkout. */
function dev_task_issue(): ?int
{
    $branch = trim(capture(['git', 'rev-parse', '--abbrev-ref', 'HEAD'], context: context()->withAllowFailure()));

    return 1 === preg_match('{^task/issue-(\d{1,4})$}', $branch, $match) ? (int) $match[1] : null;
}

function dev_compose(string $command): void
{
    run(DEV_COMPOSE . ' ' . $command, context: context()->withEnvironment(dev_compose_environment()));
}

function prod_compose(string $command): void
{
    run(PROD_COMPOSE . ' ' . $command);
}

function dev_php_exec(string $command): void
{
    dev_compose(sprintf('exec -u $(id -u):$(id -g) %s %s', PHP_SERVICE, $command));
}

function prod_php_exec(string $command): void
{
    prod_compose(sprintf('exec %s %s', PHP_SERVICE, $command));
}

function stop_conflicting_dev_port_containers(): void
{
    run(<<<'BASH'
sh -lc 'set -eu;
project_name="${COMPOSE_PROJECT_NAME:-$(basename "$PWD")}";
for port in "${HTTP_PORT:-8094}" "${HTTPS_PORT:-8494}"; do
  [ -n "$port" ] || continue;
  for container_id in $(docker ps --filter "publish=${port}" --format "{{.ID}}"); do
    owner="$(docker inspect --format "{{ index .Config.Labels \"com.docker.compose.project\" }}" "$container_id" 2>/dev/null || true)";
    if [ "$owner" != "$project_name" ]; then
      container_name="$(docker inspect --format "{{.Name}}" "$container_id" 2>/dev/null || true)";
      container_name="${container_name#/}";
      echo "Stopping container ${container_name:-$container_id} bound to host port ${port}";
      docker stop "$container_id" >/dev/null;
    fi;
  done;
done'
BASH, context: context()->withEnvironment(dev_compose_environment()));
}
