#!/bin/bash

VERSION=$1
USERNAME="kacperprzybyla"

SCRIPT_DIR=$(dirname "$0")
PROJECT_ROOT=$(realpath "$SCRIPT_DIR/..")
cd "$PROJECT_ROOT"

if [ -z "$VERSION" ]; then
    echo "Usage: ./build_and_push.sh <version>"
    echo "Example: ./build_and_push.sh 1.2.3"
    exit 1
fi

echo "Building images for version $VERSION"

docker build -t $USERNAME/ecommerce-webapp:$VERSION ./app
docker build -t $USERNAME/ecommerce-proxy:$VERSION ./proxy

docker tag $USERNAME/ecommerce-webapp:$VERSION $USERNAME/ecommerce-webapp:latest
docker tag $USERNAME/ecommerce-proxy:$VERSION $USERNAME/ecommerce-proxy:latest

echo "Pushing images for version $VERSION to Docker Hub"

docker push $USERNAME/ecommerce-webapp:$VERSION
docker push $USERNAME/ecommerce-webapp:latest
docker push $USERNAME/ecommerce-proxy:$VERSION
docker push $USERNAME/ecommerce-proxy:latest

echo "Done! Images pushed:"
echo "  $USERNAME/ecommerce-webapp:$VERSION"
echo "  $USERNAME/ecommerce-proxy:$VERSION"