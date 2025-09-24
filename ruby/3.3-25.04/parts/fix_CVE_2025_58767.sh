# spellchecker: ignore libruby REXML
set -xe

function fatal() { echo "$*" >&2; exit 1; }

[ -z "$CRAFT_PART_INSTALL" ] && fatal "CRAFT_PART_INSTALL not set"

## Fix for CVE-2025-58767 ######################################################

# We are based on a libruby3.3 deb which includes rexml-3.3.9
# The vulnerable versions are < 3.4.2
# The venerable rexml package is at /usr/lib/ruby/gems/3.3.*/gems/rexml-*/**
# We replace it with rexml-3.4.4 which fixes CVE-2025-58767
# and includes some backwards compatibility fixes over 3.4.2
# https://github.com/advisories/GHSA-c2f4-jgmc-q2r5

REXML_GEM=$(find "$CRAFT_PART_INSTALL/usr/lib/ruby/gems/" -type d -name 'rexml-*' -print -quit)
[ -z "$REXML_GEM" ] && fatal "Could not find rexml gem"

function patch_rexml() {
    local url=$1
    local sha=$2
    local version=$3
    [ -z "$url" ] && fatal "No URL provided"
    [ -z "$sha" ] && fatal "No SHA256 provided"
    [ -z "$version" ] && fatal "No version provided"
    echo "Patching REXML to version $version from $url"
    
    curl -L "$url" -o /tmp/rexml.tar.gz
    echo "$sha  /tmp/rexml.tar.gz" | sha256sum -c -
    mkdir -p /tmp/rexml
    tar -xzf /tmp/rexml.tar.gz -C /tmp/rexml --strip-components=1

    # List of files and directories in the original gem to include in the new version
    # this will end up excluding things like tests, docs, etc.
    # this should be: "doc NEWS.md lib README.md LICENSE.txt"
    to_include=$(find "$REXML_GEM" -maxdepth 1 -printf '%P\n')

    rm -rf "$REXML_GEM"
    mkdir -p "$REXML_GEM"
    for item in $to_include; do
        [ -e "/tmp/rexml/$item" ] && mv "/tmp/rexml/$item" "$REXML_GEM/"
    done

    # also patch the gemspec file
    # /usr/lib/ruby/gems/3.3.0/specifications/rexml-3.3.9.gemspec
    local gemspec_file="$(dirname "$REXML_GEM")/../specifications/rexml-$REXML_VERSION.gemspec"
    [ ! -f "$gemspec_file" ] && fatal "Could not find gemspec file ($gemspec_file)"
    rm -f "$gemspec_file"
    gemspec_file="$(dirname "$REXML_GEM")/../specifications/rexml-$version.gemspec"
    [ -f /tmp/rexml/rexml.gemspec ] || fatal "Could not find new gemspec file (/tmp/rexml/rexml.gemspec)"
    mv /tmp/rexml/rexml.gemspec "$gemspec_file"
}

function patch_chisel_manifest() {
    local manifest_file="$RUBY_PART_DIR/var/lib/chisel/manifest.wall"
    [ ! -f "$manifest_file" ] && fatal "Could not find chisel manifest file ($manifest_file)"
    
    # TODO: make sure teh version / schema are as expected
    # {"jsonwall":"1.0","schema":"1.0","count":2300}

    zstdcat "$manifest_file" > /tmp/manifest.wall.json

    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/attlistdecl.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/attribute.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/cdata.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/child.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/comment.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/doctype.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-3.3.9/lib/rexml/document.rb"}

    # patch content entries to point to the new version
    content_filter='. |= if .kind == "content" and (.path | test("rexml-[0-9]+\\.[0-9]+\\.[0-9]+")) then .path |= sub("rexml-[0-9]+\\.[0-9]+\\.[0-9]+"; "rexml-\($ver)") else . end'
    cat /tmp/manifest.wall.json | jq --arg ver "$version" "$content_filter" > /tmp/manifest.wall.json.1

    cat /tmp/manifest.wall.json.1

    # cat /tmp/manifest.wall.json
    exit 99 # not implemented
}

# print version as major * 10000 + minor * 100 + patch
function version_to_number() {
    IFS=. read -r major minor patch <<<"$1"
    echo $((major * 10000 + minor * 100 + patch))
}

# REXML 3.4.4 - 2025-09-10
# https://github.com/ruby/rexml/releases/tag/v3.4.4
url="https://github.com/ruby/rexml/archive/refs/tags/v3.4.4.tar.gz"
sha="add549f0b9fbc4013a0002c10aad1c95388145066feea8fe9ddc57fa7349d4c5"
version="3.4.4"
REXML_VERSION=$(basename "$REXML_GEM" | cut -d- -f2)
LOWEST_FIXED="3.4.2"


if [ "$(version_to_number "$REXML_VERSION")" -lt "$(version_to_number "$LOWEST_FIXED")" ]; then
    patch_rexml "$url" "$sha" "$version"
    # patch_chisel_manifest
    echo "REXML upgraded to version 3.4.4"
fi
