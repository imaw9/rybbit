#!/usr/bin/env bash
# Update a running Compose installation. Infrastructure changes are separate.
set -euo pipefail
cd "$(dirname "$0")"

if [[ ! -f .env ]]; then
  echo "Missing .env. Use setup.sh for a new installation." >&2
  exit 1
fi

if ! git diff --quiet HEAD --; then
  echo "Commit or stash tracked changes before updating." >&2
  exit 1
fi
git pull --ff-only

# Fail before touching containers if this revision has no published client yet.
# Explicit CLIENT_IMAGE and legacy IMAGE_TAG values still take precedence.
revision=$(git rev-parse HEAD)
export SELFHOST_TAG="sha-$revision"
docker compose config --quiet

running_image() {
  local container
  container=$(docker compose ps -q "$1")
  if [[ -z "$container" ]]; then
    echo "Expected a running $1 container. Check docker compose ps." >&2
    return 1
  fi
  docker inspect --format '{{.Image}}' "$container"
}

previous_client=$(running_image client)
previous_backend=$(running_image backend)
docker compose pull backend client

start_apps() {
  docker compose up -d --no-deps --no-build --pull never --wait --wait-timeout 180 backend client
}

if start_apps; then
  echo "Backend and client are healthy."
  exit 0
fi

# Local image IDs survive a moved tag. Never pull during rollback.
echo "Update failed. Restoring the previous application images." >&2
export CLIENT_IMAGE="rybbit-rollback/client:$$"
export BACKEND_IMAGE="rybbit-rollback/backend:$$"
docker image tag "$previous_client" "$CLIENT_IMAGE"
docker image tag "$previous_backend" "$BACKEND_IMAGE"
if start_apps; then
  echo "Previous images restored. Review .env and the Compose configuration before retrying." >&2
else
  echo "Rollback failed. Inspect docker compose ps and docker compose logs backend client." >&2
fi
exit 1
