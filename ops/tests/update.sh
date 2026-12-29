#!/usr/bin/env bash
# Exercise the updater against disposable containers. No Rybbit data or ports.
set -euo pipefail
cd "$(dirname "$0")/../.."
unset IMAGE_TAG CLIENT_IMAGE BACKEND_IMAGE SELFHOST_TAG COMPOSE_FILE COMPOSE_PROFILES
export COMPOSE_PROJECT_NAME="rybbit-update-test-$$"
images() { docker compose --env-file .env.example config --images; }
images | grep -Fx 'ghcr.io/imaw9/rybbit-client:selfhost'
SELFHOST_TAG=sha-test images | grep -Fx 'ghcr.io/imaw9/rybbit-client:sha-test'
IMAGE_TAG=v2.10.0 images | grep -Fx 'ghcr.io/rybbit-io/rybbit-client:v2.10.0'
IMAGE_TAG=v2.10.0 images | grep -Fx 'ghcr.io/rybbit-io/rybbit-backend:v2.10.0'
CLIENT_IMAGE=example/client:1 IMAGE_TAG=legacy images | grep -Fx 'example/client:1'
BACKEND_IMAGE=example/backend:2 IMAGE_TAG=legacy images | grep -Fx 'example/backend:2'

tmp=$(mktemp -d)
cp update.sh "$tmp/"
cd "$tmp"
export COMPOSE_FILE="$tmp/compose.yml"
cat > compose.yml <<'YAML'
services:
  database:
    image: busybox:1.36.1
    command: sleep 600
    stop_grace_period: 1s
  backend:
    image: ${BACKEND_IMAGE:-busybox:1.36.1}
    command: sleep 600
    stop_grace_period: 1s
    depends_on: [database]
    healthcheck:
      test: ["CMD", "true"]
      interval: 1s
  client:
    image: ${CLIENT_IMAGE:-busybox:1.36.1}
    command: sleep 600
    stop_grace_period: 1s
    depends_on:
      backend:
        condition: service_healthy
    healthcheck:
      test: ["CMD-SHELL", "busybox | head -1 | grep -q 'v1.36'"]
      interval: 1s
      retries: 2
YAML
# Keep Git operations local and verify the updater never stashes local edits.
git init -q
git add update.sh compose.yml
git -c user.name=Test -c user.email=test@example.invalid commit -qm fixture
git remote add origin "$tmp"
git fetch -q origin
git branch --set-upstream-to="origin/$(git branch --show-current)"
touch .env
cleanup() {
  docker compose down --timeout 1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
docker compose up -d --wait
db=$(docker compose ps -q database)
client=$(docker compose ps -q client)
backend=$(docker compose ps -q backend)

echo '# local edit' >> compose.yml
if ./update.sh; then exit 1; fi
grep -Fx '# local edit' compose.yml
git show HEAD:compose.yml > compose.yml
if CLIENT_IMAGE=127.0.0.1:1/unavailable:1 ./update.sh; then exit 1; fi
[[ $(docker compose ps -q client) == "$client" && $(docker compose ps -q backend) == "$backend" ]]

# A healthy backend upgrade followed by an unhealthy client must restore both.
if CLIENT_IMAGE=busybox:1.37.0 BACKEND_IMAGE=busybox:1.37.0 ./update.sh; then exit 1; fi
for service in client backend; do
  container=$(docker compose ps -q "$service")
  [[ $(docker inspect -f '{{.State.Health.Status}}' "$container") == healthy ]]
  [[ $(docker inspect -f '{{.Image}}' "$container") == "$(docker image inspect -f '{{.Id}}' busybox:1.36.1)" ]]
  tag=$(docker inspect -f '{{.Config.Image}}' "$container")
  [[ "$tag" == "rybbit-rollback/$service:"* ]]
  docker image rm "$tag"
done
BACKEND_IMAGE=busybox:1.37.0 ./update.sh
[[ $(docker inspect -f '{{.Config.Image}}' "$(docker compose ps -q backend)") == busybox:1.37.0 ]]
[[ $(docker compose ps -q database) == "$db" ]]
echo "Update and rollback checks passed."
