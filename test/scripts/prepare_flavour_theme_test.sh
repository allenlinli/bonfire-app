#!/bin/sh
set -eu

script=$(cd "$(dirname "$0")/../.." && pwd)/prepare-flavour-theme.sh
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cd "$fixture"

mkdir -p config/themes
printf 'shared theme\n' > config/themes/ocean.css
mkdir -p extensions/example/themes deps/example/themes
printf 'local theme\n' > extensions/example/themes/theme.css
printf 'dependency theme\n' > deps/example/themes/theme.css

sh "$script" example
{ cat config/themes/ocean.css; echo; cat extensions/example/themes/theme.css; } > expected.css
cmp expected.css assets/css/current_flavour_theme.css

rm extensions/example/themes/theme.css
sh "$script" example deps/bonfire_ui_common/assets/css/current_flavour_theme.css
{ cat config/themes/ocean.css; echo; cat deps/example/themes/theme.css; } > expected.css
cmp expected.css deps/bonfire_ui_common/assets/css/current_flavour_theme.css

sh "$script" no-theme deps/bonfire_ui_common/assets/css/current_flavour_theme.css
cmp config/themes/ocean.css deps/bonfire_ui_common/assets/css/current_flavour_theme.css

sh "$script" no-theme
cmp config/themes/ocean.css assets/css/current_flavour_theme.css
printf 'Theme preparation: local source, dependency source, Docker destination, and stale-file clearing passed.\n'
