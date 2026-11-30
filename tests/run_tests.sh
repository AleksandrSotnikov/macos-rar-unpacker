#!/bin/bash
# Прогоняет extract.sh из собранного приложения на тестовых архивах.
set -u
cd "$(dirname "$0")/.."
export LC_ALL=en_US.UTF-8
X=("/bin/bash" "build/Распаковщик RAR.app/Contents/Resources/extract.sh")
W="$(mktemp -d)" && W="$(cd "$W" && pwd -P)" && [ -n "$W" ] && [ "$W" != / ] || { echo "не удалось создать временную папку" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
python3 -I tests/make_test_rars.py "$W" || exit 1

pass=0 fail=0
ok()  { echo "  ✓ $1"; pass=$((pass + 1)); }
bad() { echo "  ✗ $1"; fail=$((fail + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

echo "1. RAR4, несколько файлов → папка с именем архива"
out="$("${X[@]}" "$W/несколько файлов.rar" 2>&1)"; echo "     → $out"
check "папка создана" '[ "$out" = "$W/несколько файлов" ]'
check "содержимое верное" '[ "$(cat "$W/несколько файлов/привет.txt")" = "Привет из RAR4!" ] && [ -f "$W/несколько файлов/readme.txt" ]'

echo "2. RAR4, одна папка внутри → без лишней вложенности"
out="$("${X[@]}" "$W/папка внутри.rar" 2>&1)"; echo "     → $out"
check "папка «Документы» рядом с архивом" '[ "$out" = "$W/Документы" ] && [ -f "$W/Документы/вложенная/ещё.txt" ]'
check "временная папка убрана" '[ -z "$(ls -A "$W" | grep "^\.unrar-")" ]'

echo "3. RAR5, один файл (+ повторная распаковка и карантин)"
xattr -w com.apple.quarantine "0081;00000000;Safari;" "$W/отчёт.rar"
out="$("${X[@]}" "$W/отчёт.rar" 2>&1)"; echo "     → $out"
check "файл рядом с архивом" '[ "$out" -ef "$W/отчёт.txt" ] && [ "$(cat "$W/отчёт.txt")" = "RAR5 работает ✓" ]'
check "метка карантина перенесена" 'xattr -p com.apple.quarantine "$W/отчёт.txt" >/dev/null 2>&1'
out="$("${X[@]}" "$W/отчёт.rar" 2>&1)"; echo "     → $out"
check "повтор не затирает: «отчёт 2.txt»" '[ "$out" -ef "$W/отчёт 2.txt" ] && [ "$out" != "$W/отчёт.txt" ]'

echo "4. Многотомный RAR (part1 + part2)"
plan="$("${X[@]}" --plan "$W/тома.part2.rar" "$W/тома.part1.rar" "$W/отчёт.rar" 2>&1)"; printf '     plan: %s\n' "$plan"
check "оба тома свелись к одному архиву" '[ "$(printf "%s\n" "$plan" | grep -c "тома.part")" = 1 ] && printf "%s\n" "$plan" | grep -q "тома.part1.rar"'
out="$("${X[@]}" "$W/тома.part1.rar" 2>&1)"; echo "     → $out"
check "файл собран из двух томов без ошибок" 'cmp -s "$W/большой.bin" "$W/большой.bin.expected"'

echo "5. Зашифрованный"
out="$("${X[@]}" "$W/с паролем.rar" 2>&1)"; rc=$?; echo "     → [$rc] $out"
check "понятная ошибка про пароль" '[ $rc -ne 0 ] && [[ "$out" == *паролем* ]]'
check "мусор не оставлен" '[ ! -e "$W/секрет.txt" ] && [ ! -e "$W/с паролем" ]'

echo "6. Не архив"
out="$("${X[@]}" "$W/не архив.rar" 2>&1)"; rc=$?; echo "     → [$rc] $out"
check "понятная ошибка" '[ $rc -ne 0 ] && [[ "$out" == *"не похож на архив"* ]]'

echo "7. Нет первого тома"
mv "$W/тома.part1.rar" "$W/x"
plan="$("${X[@]}" --plan "$W/тома.part2.rar" 2>&1)"; printf '     plan: %s\n' "$plan"
check "сообщает, что нет part1" '[[ "$plan" == E*"не найден первый том"* ]]'
mv "$W/x" "$W/тома.part1.rar"

echo "8. Старая схема томов (.rar + .r00)"
cp "$W/тома.part1.rar" "$W/старые.rar"; cp "$W/тома.part2.rar" "$W/старые.r00"; rm -f "$W/большой.bin"
plan="$("${X[@]}" --plan "$W/старые.r00" "$W/старые.rar" 2>&1)"; printf '     plan: %s\n' "$plan"
check "свелись к старые.rar" '[ "$plan" = "A	$W/старые.rar" ]'
out="$("${X[@]}" "$W/старые.rar" 2>&1)"; echo "     → $out"
check "файл собран" 'cmp -s "$W/большой.bin" "$W/большой.bin.expected"'

echo "9. Ни одной временной папки не осталось"
check "чисто" '[ -z "$(ls -A "$W" | grep "^\.unrar-")" ]'

echo
echo "Итого: $pass прошло, $fail не прошло"
[ "$fail" -eq 0 ]
