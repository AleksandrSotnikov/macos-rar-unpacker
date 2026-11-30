#!/bin/bash
# Помощник приложения «Распаковщик RAR».
#
#   extract.sh --plan ФАЙЛ…   Для каждого файла находит первый том архива и печатает
#                             «A<tab>путь» (повторы убираются) или «E<tab>имя<tab>причина».
#   extract.sh АРХИВ          Распаковывает архив (со всеми томами) рядом с ним.
#                             stdout: путь к результату и, если было, предупреждение.
#                             Ошибка: текст в stderr, код выхода 1.
#
# Как в Archive Utility: если в архиве один файл или одна папка, они кладутся
# прямо рядом с архивом, иначе всё собирается в папку с именем архива.
# Сама распаковка — программа rarx рядом с этим скриптом.

set -u
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
HERE="$(cd "$(dirname "$0")" && pwd)"

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
is_digits() { case "$1" in '' | *[!0-9]*) return 1 ;; esac; return 0; }

# Печатает пути всех томов архива, первый том — первым.
volumes_of() {
  local f="$1" dir name ext lext base tok num stem width n p found old=0
  if [ -d "$f" ]; then echo "это папка, а не архив" >&2; return 1; fi
  if [ ! -f "$f" ]; then echo "файл не найден" >&2; return 1; fi
  dir="$(cd "$(dirname "$f")" && pwd -P)" || return 1
  name="$(basename "$f")"
  ext="${name##*.}"
  base="${name%.*}"
  if [ "$ext" = "$name" ]; then echo "$dir/$name"; return 0; fi
  lext="$(lower "$ext")"

  # Новый стиль: имя.part1.rar, имя.part2.rar, …
  if [ "$lext" = rar ] && [ "$base" != "${base%.*}" ]; then
    tok="${base##*.}"
    num="${tok#[Pp][Aa][Rr][Tt]}"
    if [ "$num" != "$tok" ] && is_digits "$num"; then
      stem="${base%.*}"
      tok="${tok%"$num"}"
      width=${#num}
      n=1
      while p="$dir/$stem.$tok$(printf "%0${width}d" "$n").$ext" && [ -f "$p" ]; do
        echo "$p"
        n=$((n + 1))
      done
      if [ "$n" -eq 1 ]; then
        echo "не найден первый том ($stem.$tok$(printf "%0${width}d" 1).$ext)" >&2
        return 1
      fi
      return 0
    fi
  fi

  # Старый стиль: имя.rar, имя.r00, имя.r01, …
  case "$lext" in
    r[0-9][0-9]) old=1 ;;
    rar) if [ -f "$dir/$base.r00" ] || [ -f "$dir/$base.R00" ]; then old=1; fi ;;
  esac
  if [ "$old" = 1 ]; then
    found=""
    for p in "$dir/$base.rar" "$dir/$base.RAR" "$dir/$base.Rar"; do
      if [ -f "$p" ]; then found="$p"; break; fi
    done
    if [ -z "$found" ]; then echo "не найден первый том ($base.rar)" >&2; return 1; fi
    echo "$found"
    n=0
    while [ "$n" -le 99 ]; do
      p="$dir/$base.$(printf 'r%02d' "$n")"
      [ -f "$p" ] || p="$dir/$base.$(printf 'R%02d' "$n")"
      [ -f "$p" ] || break
      echo "$p"
      n=$((n + 1))
    done
    return 0
  fi

  echo "$dir/$name"
}

# Имя папки для результата: «фильм.part1.rar» → «фильм», «x.tar.gz» → «x».
out_name() {
  local name base tok num
  name="$(basename "$1")"
  base="${name%.*}"
  [ -n "$base" ] || base="$name"
  case "$(lower "$base")" in *.tar) base="${base%.*}" ;; esac
  tok="${base##*.}"
  num="${tok#[Pp][Aa][Rr][Tt]}"
  if [ "$tok" != "$base" ] && [ "$num" != "$tok" ] && is_digits "$num"; then base="${base%.*}"; fi
  printf '%s' "$base"
}

# Свободное имя в папке: «отчёт.txt» → «отчёт 2.txt», «Папка» → «Папка 2».
unique_path() {
  local dir="$1" name="$2" kind="$3" stem ext n=2 cand
  cand="$dir/$name"
  if [ ! -e "$cand" ] && [ ! -L "$cand" ]; then echo "$cand"; return; fi
  stem="$name"
  ext=""
  if [ "$kind" = file ]; then
    case "$name" in ?*.*) stem="${name%.*}"; ext=".${name##*.}" ;; esac
  fi
  while cand="$dir/$stem $n$ext" && { [ -e "$cand" ] || [ -L "$cand" ]; }; do n=$((n + 1)); done
  echo "$cand"
}

explain() {
  case "$1" in
    "") echo "неизвестная ошибка" ;;
    *"Unrecognized archive format"*) echo "файл не похож на архив или повреждён" ;;
    *runcated* | *"Premature end"* | *"nexpected end"*) echo "архив обрезан или не хватает тома ($1)" ;;
    *) echo "$1" ;;
  esac
}

# ---------- режим --plan ----------
if [ "${1:-}" = "--plan" ]; then
  shift
  seen=$'\n'
  errf="$(mktemp -t rarplan)"
  for f in "$@"; do
    f="${f%/}"
    if vols="$(volumes_of "$f" 2>"$errf")"; then
      first="$(printf '%s\n' "$vols" | head -n 1)"
      case "$seen" in
        *$'\n'"$first"$'\n'*) ;;
        *) seen="$seen$first"$'\n'; printf 'A\t%s\n' "$first" ;;
      esac
    else
      printf 'E\t%s\t%s\n' "$(basename "$f")" "$(tr '\n' ' ' <"$errf")"
    fi
  done
  rm -f "$errf"
  exit 0
fi

# ---------- распаковка одного архива ----------
archive="${1:?нужен путь к архиву}"
list="$(volumes_of "$archive")" || exit 1
vols=()
while IFS= read -r line; do
  [ -n "$line" ] && vols+=("$line")
done <<EOF
$list
EOF
first="${vols[0]}"
dir="$(dirname "$first")"
if [ ! -w "$dir" ]; then echo "нет прав на запись в папку «$(basename "$dir")»" >&2; exit 1; fi

tmp="$(mktemp -d "$dir/.unrar-XXXXXX")" || { echo "не удалось создать временную папку" >&2; exit 1; }
errf="$(mktemp -t unrar)"
trap 'rm -rf "$tmp"; rm -f "$errf"' EXIT
chmod 755 "$tmp"

"$HERE/rarx" "$tmp" "${vols[@]}" 2>"$errf"
rc=$?
msg="$(head -n 5 "$errf" | tr '\n' ' ' | sed 's/[[:space:]]*$//')"

if [ "$rc" -eq 3 ]; then
  echo "архив защищён паролем, а встроенная в macOS библиотека зашифрованные RAR не открывает" >&2
  exit 1
fi
count="$(ls -A "$tmp" | wc -l | tr -d ' ')"
if [ "$count" -eq 0 ]; then
  if [ "$rc" -eq 0 ]; then echo "архив пуст" >&2; else explain "$msg" >&2; fi
  exit 1
fi
warn=""
[ "$rc" -eq 0 ] || warn="распаковано не полностью: $(explain "$msg")"

shopt -s nullglob dotglob
items=("$tmp"/*)
shopt -u nullglob dotglob
if [ "${#items[@]}" -eq 1 ]; then
  item="${items[0]}"
  kind=file
  if [ -d "$item" ] && [ ! -L "$item" ]; then kind=dir; fi
  target="$(unique_path "$dir" "$(basename "$item")" "$kind")"
  mv "$item" "$target" || { echo "не удалось переместить результат" >&2; exit 1; }
  rmdir "$tmp"
else
  target="$(unique_path "$dir" "$(out_name "$first")" dir)"
  mv "$tmp" "$target" || { echo "не удалось переместить результат" >&2; exit 1; }
fi
tmp="" # результат на месте — временную папку больше не трогаем

# Если архив скачан из интернета, помечаем распакованное так же (как это делает
# Archive Utility), чтобы Gatekeeper проверял программы из архива.
q="$(xattr -p com.apple.quarantine "$first" 2>/dev/null || true)"
if [ -n "$q" ]; then xattr -w -r com.apple.quarantine "$q" "$target" 2>/dev/null || true; fi

printf '%s\n' "$target"
[ -z "$warn" ] || printf '%s\n' "$warn"
exit 0
