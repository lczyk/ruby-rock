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

REXML_GEM=$(find "$CRAFT_PART_INSTALL/usr/lib/ruby/gems/3.3.0/gems" -type d -name 'rexml-*' -print -quit)
[ -z "$REXML_GEM" ] && fatal "Could not find rexml gem"

function patch_rexml() {
    local url=$1
    local sha=$2
    [ -z "$url" ] && fatal "No URL provided"
    [ -z "$sha" ] && fatal "No SHA256 provided"
    echo "Patching REXML to version $NEW_VERSION from $url"
    
    curl -L "$url" -o /tmp/rexml.tar.gz
    echo "$sha  /tmp/rexml.tar.gz" | sha256sum -c -
    mkdir -p /tmp/rexml
    tar -xzf /tmp/rexml.tar.gz -C /tmp/rexml --strip-components=1

    (
        cd /tmp/rexml || exit 1
        gem build rexml.gemspec
        [ ! -f "rexml-$NEW_VERSION.gem" ] && fatal "Could not build rexml gem"
        export GEM_HOME="$CRAFT_PART_INSTALL/usr/lib/ruby/gems/3.3.0"
        export GEM_PATH=$GEM_HOME
        gem list | grep -E "^rexml \($OLD_VERSION\)" || fatal "Old rexml version $OLD_VERSION not found in gem list"
        gem uninstall \
            --all \
            -ignore-dependencies \
            --executables \
            --force \
            rexml -v "$OLD_VERSION"
        gem install \
            --no-document \
            --force \
            --ignore-dependencies \
            --conservative \
            --local \
            --verbose \
            "rexml-$NEW_VERSION.gem"
    )

    # update the path to the new gem
    REXML_GEM="$CRAFT_PART_INSTALL/usr/lib/ruby/gems/3.3.0/gems/rexml-$NEW_VERSION"
    [ -d "$REXML_GEM" ] || fatal "Could not find new rexml gem at $REXML_GEM"
}

# spellchecker: ignore zstdcat jsonwall attlistdecl zstd
function patch_chisel_manifest() {
    local manifest_file="$CRAFT_PART_INSTALL/var/lib/chisel/manifest.wall"
    [ ! -f "$manifest_file" ] && fatal "Could not find chisel manifest file ($manifest_file)"
    
    zstdcat "$manifest_file" > /tmp/manifest.wall.json

    # strip and check the header line:
    # {"jsonwall":"1.0","schema":"1.0","count":2300}
    local header=$(head -n1 /tmp/manifest.wall.json)
    local n_lines=$(wc -l < /tmp/manifest.wall.json)
    tail -n+2 /tmp/manifest.wall.json | sponge /tmp/manifest.wall.json
    [[ "$(echo "$header" | jq -r '.count')" -ne "$n_lines" ]] && \
        fatal "Count in manifest header does not match number of entries ($n_lines != $(echo "$header" | jq '.count'))"
    [[ "$(echo "$header" | jq -r '.jsonwall')" != "1.0" ]] && fatal "Unexpected jsonwall version in manifest header. Expected 1.0, got $(echo "$header" | jq '.jsonwall')"
    [[ "$(echo "$header" | jq -r '.schema')" != "1.0" ]] && fatal "Unexpected schema version in manifest header. Expected 1.0, got $(echo "$header" | jq '.schema')"

    # remove any line in the manifest which contains 'rexml-<old-version>'
    cat /tmp/manifest.wall.json | sed -e "/rexml-$OLD_VERSION/d" | sponge /tmp/manifest.wall.json

    # recreate content entries for the new rexml gem. they look kind of like this:
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-<new-version>/lib/rexml/attlistdecl.rb"}
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-<new-version>/lib/rexml/attribute.rb"}
    local rexml_gem="${REXML_GEM#"$CRAFT_PART_INSTALL"}" # make path relative to root in the rock
    find "$REXML_GEM" -printf "{\"kind\":\"content\",\"slice\":\"libruby3.3_core\",\"path\":\"$rexml_gem/%P\"}\n" | \
        sponge -a /tmp/manifest.wall.json

    # recreate path entries for the new rexml gem. they look kind of like this:
    # {"kind":"path","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-<new-version>/","mode":"0755","slices":["libruby3.3_core"]}
    # {"kind":"path","path":"/usr/lib/ruby/gems/3.3.0/gems/rexml-<new-version>/LICENSE.txt","mode":"0644","slices":["libruby3.3_core"],"sha256":"a5e3042dacb53eebda91f3b1caefbfec8307711df8c4ed1ed20e4e97c43307a4","size":1282}
    ( # directories
        find "$REXML_GEM" -type d | while read -r dir; do
            local mode=$(stat -c '%04a' "$dir")
            local dir="${dir#"$CRAFT_PART_INSTALL"}" # make path relative to root in the rock
            [ -z "$dir" ] && continue
            echo "{\"kind\":\"path\",\"path\":\"$dir\",\"mode\":\"$mode\",\"slices\":[\"libruby3.3_core\"]}"
        done
    ) | sponge -a /tmp/manifest.wall.json
    ( # files
        find "$REXML_GEM" -type f | while read -r file; do
            local mode=$(stat -c '%04a' "$file")
            local sha=$(sha256sum "$file" | cut -d' ' -f1)
            local size=$(stat -c '%s' "$file")
            local file="${file#"$CRAFT_PART_INSTALL"}"
            [ -z "$file" ] && continue
            echo "{\"kind\":\"path\",\"path\":\"$file\",\"mode\":\"$mode\",\"slices\":[\"libruby3.3_core\"],\"sha256\":\"$sha\",\"size\":$size}"
        done
    ) | sponge -a /tmp/manifest.wall.json

    # recreate the gemspec entry
    # {"kind":"content","slice":"libruby3.3_core","path":"/usr/lib/ruby/gems/3.3.0/specifications/rexml-<new-version>.gemspec"}
    local gemspec_file="/usr/lib/ruby/gems/3.3.0/specifications/rexml-$NEW_VERSION.gemspec"
    [ ! -f "$CRAFT_PART_INSTALL$gemspec_file" ] && fatal "Could not find gemspec file ($CRAFT_PART_INSTALL$gemspec_file)"
    local mode=$(stat -c '%04a' "$CRAFT_PART_INSTALL$gemspec_file")
    local sha=$(sha256sum "$CRAFT_PART_INSTALL$gemspec_file" | cut -d' ' -f1)
    local size=$(stat -c '%s' "$CRAFT_PART_INSTALL$gemspec_file")
    echo "{\"kind\":\"path\",\"path\":\"$gemspec_file\",\"mode\":\"$mode\",\"slices\":[\"libruby3.3_core\"],\"sha256\":\"$sha\",\"size\":$size}" | \
        sponge -a /tmp/manifest.wall.json

    # finally, recreate the header line with updated count
    local n_lines=$(wc -l < /tmp/manifest.wall.json)
    echo "{\"jsonwall\":\"1.0\",\"schema\":\"1.0\",\"count\":$((n_lines + 1))}" \
        | cat - /tmp/manifest.wall.json | sponge /tmp/manifest.wall.json
    
    # and compress back to zstd
    rm -f "$manifest_file"
    zstd --rm -T0 --fast -o "$manifest_file" /tmp/manifest.wall.json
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
NEW_VERSION="3.4.4"
OLD_VERSION=$(basename "$REXML_GEM" | cut -d- -f2)
LOWEST_FIXED="3.4.2"


if [ "$(version_to_number "$OLD_VERSION")" -lt "$(version_to_number "$LOWEST_FIXED")" ]; then
    patch_rexml "$url" "$sha"
    patch_chisel_manifest
    echo "REXML upgraded to version 3.4.4"
fi
