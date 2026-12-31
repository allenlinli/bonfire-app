#!/bin/sh
set -eu

flavour=${1:?Usage: prepare-flavour-theme.sh FLAVOUR [DESTINATION]}
destination=${2:-assets/css/current_flavour_theme.css}

mkdir -p "$(dirname "$destination")"
# Start fresh so switching flavours never retains the previous flavour's rules.
cp config/themes/ocean.css "$destination"
for source in "extensions/$flavour/themes/theme.css" "deps/$flavour/themes/theme.css"; do
    if [ -f "$source" ]; then
        printf '\n' >> "$destination"
        cat "$source" >> "$destination"
        echo "Added flavour theme from $source to $destination"
        exit 0
    else
        echo "No theme found for flavour $flavour at $source"
    fi
done
