#!/bin/bash
# Собирает «Распаковщик RAR» из исходников и ставит его в ~/Applications.
#
#   ./install.sh             собрать и установить
#   ./install.sh --default   то же самое + открывать им файлы .rar по двойному щелчку
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Распаковщик RAR.app"
ditto "build/Распаковщик RAR.app" "$HOME/Applications/Распаковщик RAR.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$HOME/Applications/Распаковщик RAR.app"
echo "Установлено: ~/Applications/Распаковщик RAR.app"

if [ "${1:-}" = "--default" ]; then
  swift tools/set_default_rar.swift "$HOME/Applications/Распаковщик RAR.app"
fi
