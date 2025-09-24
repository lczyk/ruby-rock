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
