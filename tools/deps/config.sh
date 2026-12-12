# --------------------------------------------------------------------
# !\file config.sh
# !\brief Read user defaults before project declarations in the same parser.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
read_manifest() (
    config_dir=${MAKESHIFT_HOME:-$HOME/.makeshift}
    config=$config_dir/config
    if [ -L "$config" ] || { [ -e "$config" ] && [ ! -f "$config" ]; }; then
        printf 'Unsafe user configuration %s\n' "$config" >&2
        exit 2
    fi
    if [ -f "$config" ]; then
        MS_CONFIG_DIR=$(CDPATH= cd -P "$config_dir" && pwd -P)
        export MS_CONFIG_DIR
        awk -v apply_options="${4:-0}" -v query="$1" -v wanted="${3:-}" -f "$tools/manifest.awk" user_config=1 "$config" user_config=0 "$2"
    else
        awk -v apply_options="${4:-0}" -v query="$1" -v wanted="${3:-}" -f "$tools/manifest.awk" "$2"
    fi
)
