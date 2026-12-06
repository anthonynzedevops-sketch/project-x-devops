#!/bin/bash
set -Eeuo pipefail

NEW_TAG="$1"
APP_IMAGE="project-x-app"
CONTAINER="project-x-container"
APP_DIR="/opt/project-x"

cd "$APP_DIR"

PREVIOUS_TAG=""

if [ -f current-image ]; then
    PREVIOUS_TAG=$(cat current-image)
fi

if [ -z "$PREVIOUS_TAG" ] || ! docker image inspect "$APP_IMAGE:$PREVIOUS_TAG" >/dev/null 2>&1; then
    echo "ERROR: Previous working image is unavailable."
    exit 1
fi

if ! docker image inspect "$APP_IMAGE:$NEW_TAG" >/dev/null 2>&1; then
    echo "ERROR: New image does not exist."
    exit 1
fi

echo "Previous image: $PREVIOUS_TAG"
echo "Deploying image: $NEW_TAG"

docker stop "$CONTAINER" 2>/dev/null || true
docker rm "$CONTAINER" 2>/dev/null || true

if docker run -d \
    --name "$CONTAINER" \
    --restart unless-stopped \
    -p 80:5000 \
    "$APP_IMAGE:$NEW_TAG"; then
    for attempt in {1..10}; do
        if curl -fsS --max-time 3 http://127.0.0.1/health >/dev/null; then
            echo "$PREVIOUS_TAG" > previous-image
            echo "$NEW_TAG" > current-image
            echo "Deployment successful: $NEW_TAG"
            exit 0
        fi
        sleep 3
    done
fi

echo "New deployment failed. Rolling back to $PREVIOUS_TAG."

docker stop "$CONTAINER" 2>/dev/null || true
docker rm "$CONTAINER" 2>/dev/null || true

docker run -d \
    --name "$CONTAINER" \
    --restart unless-stopped \
    -p 80:5000 \
    "$APP_IMAGE:$PREVIOUS_TAG"

for attempt in {1..10}; do
    if curl -fsS --max-time 3 http://127.0.0.1/health >/dev/null; then
        echo "$PREVIOUS_TAG" > current-image
        echo "ROLLBACK SUCCESSFUL: $PREVIOUS_TAG"
        exit 1
    fi
    sleep 3
done

echo "CRITICAL: Rollback container started but health check failed."
exit 2
