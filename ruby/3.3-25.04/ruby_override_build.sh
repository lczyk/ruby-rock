# spellchecker: ignore libruby REXML
set -xe

[ -z "$CRAFT_PART_INSTALL" ] && echo "CRAFT_PART_INSTALL not set" && exit 1

SLICES=(
    base-files_base
    base-files_release-info
    base-files_chisel
    ruby_core
)

chisel cut --release ./ \
    --root "$CRAFT_PART_INSTALL" \
    "${SLICES[@]}"

## CVE-2025-58767 ##############################################
# We are based on a libruby3.3 deb which includes rexml-3.3.9
# The vulnerable versions are < 3.4.2
# The venerable rexml package is at /usr/lib/ruby/gems/3.3.*/gems/rexml-*/**
# We replace it with rexml-3.4.4 which fixes CVE-2025-58767
# and includes some backwards compatibility fixes over 3.4.2
# https://github.com/advisories/GHSA-c2f4-jgmc-q2r5

REXML_GEM=$(find "$CRAFT_PART_INSTALL/usr/lib/ruby/gems/" -type d -name 'rexml-*' -print -quit)
if [ -z "$REXML_GEM" ]; then
    echo "Could not find rexml gem"
    exit 1
fi

function patch_rexml() {
    local url=$1
    local sha=$2
    
    curl -L "$url" -o /tmp/rexml.tar.gz
    echo "$sha  /tmp/rexml.tar.gz" | sha256sum -c -
    mkdir -p /tmp/rexml
    tar -xzf /tmp/rexml.tar.gz -C /tmp/rexml --strip-components=1

    # List of files and directories in the original gem to include in the new version
    # this will end up excluding things like tests, docs, etc.
    # this should be: "doc NEWS.md lib README.md LICENSE.txt"
    to_include=$(find "$REXML_GEM" -maxdepth 1 -printf '%P\n')

    ls -l /tmp/rexml
    rm -rf "$REXML_GEM"
    mkdir -p "$REXML_GEM"
    for item in $to_include; do
        [ -e "/tmp/rexml/$item" ] && mv "/tmp/rexml/$item" "$REXML_GEM/"
    done
}

function version_to_number() {
    # print version as major * 10000 + minor * 100 + patch
    IFS=. read -r major minor patch <<<"$1"
    echo $((major * 10000 + minor * 100 + patch))
}

# REXML 3.4.4 - 2025-09-10
# https://github.com/ruby/rexml/releases/tag/v3.4.4
url="https://github.com/ruby/rexml/archive/refs/tags/v3.4.4.tar.gz"
sha="add549f0b9fbc4013a0002c10aad1c95388145066feea8fe9ddc57fa7349d4c5"
REXML_VERSION=$(basename "$REXML_GEM" | cut -d- -f2)
LOWEST_FIXED="3.4.2"

if [ "$(version_to_number "$REXML_VERSION")" -lt "$(version_to_number "$LOWEST_FIXED")" ]; then
    patch_rexml "$url" "$sha"
    echo "REXML upgraded to version 3.4.4"
fi
