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
elif docker inspect "$CONTAINER" >/dev/null 2>&1; then
    PREVIOUS_TAG=$(docker inspect --format='{{.Config.Image}}' "$CONTAINER")
    PREVIOUS_TAG="${PREVIOUS_TAG##*:}"
fi

echo "Previous image: ${PREVIOUS_TAG:-none}"
echo "Deploying image: $APP_IMAGE:$NEW_TAG"

docker stop "$CONTAINER" 2>/dev/null || true
docker rm "$CONTAINER" 2>/dev/null || true

docker run -d \
    --name "$CONTAINER" \
    --restart unless-stopped \
    -p 80:5000 \
    "$APP_IMAGE:$NEW_TAG"

for attempt in {1..10}; do
    if curl -fsS http://127.0.0.1/health >/dev/null; then
        echo "$NEW_TAG" > current-image
        if [ -n "$PREVIOUS_TAG" ]; then
            echo "$PREVIOUS_TAG" > previous-image
        fi
        echo "Deployment successful: $NEW_TAG"
        exit 0
    fi
    sleep 3
done

echo "New deployment failed. Starting rollback."

docker stop "$CONTAINER" 2>/dev/null || true
docker rm "$CONTAINER" 2>/dev/null || true

if [ -n "$PREVIOUS_TAG" ]; then
    docker run -d \
        --name "$CONTAINER" \
        --restart unless-stopped \
        -p 80:5000 \
        "$APP_IMAGE:$PREVIOUS_TAG"

    echo "Rollback started using $PREVIOUS_TAG"
else
    echo "No previous image available for rollback."
fi

exit 1
