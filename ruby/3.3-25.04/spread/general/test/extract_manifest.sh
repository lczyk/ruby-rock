#!/usr/bin/env bash
# spellchecker: ignore rockcraft skopeo zstd pidfile

set -euo pipefail

function fatal() { echo "$*" >&2; exit 1; }

function main() {
    local rock=${1:-}
    [ -z "$rock" ] && fatal "No rock provided"
    [ ! -f "$rock" ] && fatal "'$rock' does not exist"
    [[ "$rock" != *.rock ]] && fatal "'$rock' is not a .rock file"

    local name=manifest-extract
    sudo rockcraft.skopeo --insecure-policy copy "oci-archive:$rock" "docker-daemon:$name:latest" &>/dev/null

    # clean up any old container
    docker rm -f "$name" &>/dev/null || true
    docker run --name="$name" "$name" &>/dev/null &
    # shellcheck disable=2064
    trap "docker rm -f $name &>/dev/null || true" EXIT

    # wait for the container to start
    echo "waiting for a temp container to start..." >&2
    get_id() { docker ps --filter "name=$name" --format "{{.ID}}"; }
    id=$(get_id)
    while [ -z "$id" ]; do
        sleep 1
        id=$(get_id)
    done

    echo "Container started with ID: $id" >&2

    docker cp "$id":/var/lib/chisel/manifest.wall manifest.wall
    zstdcat -d manifest.wall
    rm manifest.wall
}

main "$@"