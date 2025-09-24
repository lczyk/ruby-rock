#!/usr/bin/env bash
# spellchecker: ignore rexml zstdcat

set -euo pipefail

function fatal() { echo "$*" >&2; exit 1; }

# print version as major * 10000 + minor * 100 + patch
function version_to_number() {
    IFS=. read -r major minor patch <<<"$1"
    echo $((major * 10000 + minor * 100 + patch))
}

## MAIN ########################################################################

LOWEST_FIXED="3.4.2"

function main() {
    local manifest="$1"
    [ -z "$manifest" ] && fatal "No manifest file provided"
    [ ! -f "$manifest" ] && fatal "Manifest file '$manifest' does not exist"
    
    # extract the rexml version from the manifest file
    local rexml_lines=$(zstdcat "$manifest" \
        | grep -E 'rexml-[0-9]+\.[0-9]+\.[0-9]+' || true)
    [ -z "$rexml_lines" ] && fatal "No rexml entries found in manifest"
    readarray -t version_numbers <<<"$(echo "$rexml_lines" \
        | grep -oE 'rexml-[0-9]+\.[0-9]+\.[0-9]+' | sed 's/rexml-//g' || true)"
    # remove duplicates and sort
    mapfile -t version_numbers < <(printf "%s\n" "${version_numbers[@]}" | sort -u)
    
    [ ${#version_numbers[@]} -eq 0 ] && \
        fatal "No rexml versions found in manifest"
    [ ${#version_numbers[@]} -gt 1 ] && \
        fatal "Multiple rexml versions found in manifest: ${version_numbers[*]}"
    rexml_version="${version_numbers[0]}"

    echo "Detected rexml version: $rexml_version"

    if [ "$(version_to_number "$rexml_version")" -lt "$(version_to_number "$LOWEST_FIXED")" ]; then
        fatal "rexml version $rexml_version is less than the lowest fixed version $LOWEST_FIXED"
    fi

}

main "$@"