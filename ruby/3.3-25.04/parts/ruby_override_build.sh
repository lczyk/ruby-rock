# spellchecker: ignore
set -xe

function fatal() { echo "$*" >&2; exit 1; }

[ -z "$CRAFT_PART_INSTALL" ] && fatal "CRAFT_PART_INSTALL not set"

SLICES=(
    base-files_base
    base-files_release-info
    base-files_chisel
    ruby_core
)

chisel cut --release ./ \
    --root "$CRAFT_PART_INSTALL" \
    "${SLICES[@]}"
