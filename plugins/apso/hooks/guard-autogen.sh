#!/bin/sh
# PreToolUse guard for the Edit and Write tools. apso generate rewrites the
# generated autogen directories of an Apso project, so an edit there is lost.
# Blocks (exit 2, message on stderr) when the target file is under one of them,
# relative to the nearest directory that holds .apsorc. Allows everything else,
# and fails open on input it cannot read. POSIX sh and awk only.

# Read the hook input and print two lines: tool_name, then file_path made
# absolute (against cwd, or $PWD) and normalized. A small JSON scanner takes
# tool_name and cwd from the top-level object and file_path from tool_input only.
parsed=$(awk '
{ s = s $0 "\n" }
function wanted(d) {
  if (d == 1 && type[1] == "o" && (key[1] == "tool_name" || key[1] == "cwd")) return 1
  if (d == 2 && type[1] == "o" && key[1] == "tool_input" && type[2] == "o" && key[2] == "file_path") return 1
  return 0
}
END {
  n = split(s, ch, "")
  depth = 0; i = 1
  while (i <= n) {
    c = ch[i]
    if (c == "\"") {
      iskey = (depth > 0 && type[depth] == "o" && expect[depth] == "key")
      keep = iskey || wanted(depth)
      v = ""; i++
      while (i <= n && ch[i] != "\"") {
        if (ch[i] == "\\") {
          e = ch[i + 1]
          if (keep) {
            if (e == "n") v = v "\n"
            else if (e == "t") v = v "\t"
            else if (e == "u" || e == "b" || e == "f" || e == "r") v = v "\\" e
            else v = v e
          }
          i += 2
          continue
        }
        if (keep) v = v ch[i]
        i++
      }
      if (i > n) exit 0
      i++
      if (iskey) { key[depth] = v; expect[depth] = "colon" }
      else if (keep) {
        if (depth == 1 && key[1] == "tool_name" && !("tool" in got)) { tool = v; got["tool"] = 1 }
        else if (depth == 1 && key[1] == "cwd" && !("cwd" in got)) { cwd = v; got["cwd"] = 1 }
        else if (depth == 2 && !("fp" in got)) { fp = v; got["fp"] = 1 }
      }
      continue
    }
    if (c == "{") { depth++; type[depth] = "o"; expect[depth] = "key"; key[depth] = "" }
    else if (c == "[") { depth++; type[depth] = "a"; key[depth] = "" }
    else if (c == "}" || c == "]") { if (depth > 0) depth-- }
    else if (c == ":") { if (depth > 0) expect[depth] = "value" }
    else if (c == ",") { if (depth > 0 && type[depth] == "o") { expect[depth] = "key"; key[depth] = "" } }
    i++
  }
  if (tool == "" || fp == "") exit 0
  if (substr(fp, 1, 1) != "/") {
    base = cwd
    if (substr(base, 1, 1) != "/") base = ENVIRON["PWD"]
    fp = base "/" fp
  }
  m = split(fp, seg, "/"); k = 0
  for (j = 1; j <= m; j++) {
    if (seg[j] == "" || seg[j] == ".") continue
    if (seg[j] == "..") { if (k > 0) k--; continue }
    out[++k] = seg[j]
  }
  path = ""
  for (j = 1; j <= k; j++) path = path "/" out[j]
  if (path == "") path = "/"
  print tool
  print path
}' 2>/dev/null) || exit 0

tool=$(printf '%s\n' "$parsed" | sed -n 1p)
path=$(printf '%s\n' "$parsed" | sed -n '2,$p')
case "$tool" in Edit|Write) ;; *) exit 0 ;; esac
[ -n "$path" ] || exit 0

# Nearest directory at or above the target's directory that holds .apsorc.
dir=${path%/*}
while :; do
  [ -f "${dir:-}/.apsorc" ] && break
  [ -z "$dir" ] && exit 0
  dir=${dir%/*}
done
rel=${path#"$dir"/}

# rootFolder from .apsorc: only a string value of a top-level key, read by a
# JSON scanner, so the value can start on a later line. The last rootFolder key
# wins, as in JSON.parse. Any other value type gives no custom root.
root=$(awk '
{ s = s $0 "\n" }
END {
  n = split(s, ch, "")
  depth = 0; i = 1; found = 0; root = ""
  while (i <= n) {
    c = ch[i]
    if (c == "\"") {
      iskey = (depth > 0 && type[depth] == "o" && expect[depth] == "key")
      isroot = (depth == 1 && type[1] == "o" && key[1] == "rootFolder" && expect[1] == "value")
      v = ""; i++
      while (i <= n && ch[i] != "\"") {
        if (ch[i] == "\\") {
          e = ch[i + 1]
          if (e == "\"" || e == "\\" || e == "/") v = v e
          else v = v "\\" e
          i += 2
          continue
        }
        v = v ch[i]
        i++
      }
      if (i > n) exit 0
      i++
      if (iskey) {
        key[depth] = v; expect[depth] = "colon"
        if (depth == 1 && v == "rootFolder") { found = 0; root = "" }
      } else {
        if (isroot) { root = v; found = 1 }
        if (depth > 0) expect[depth] = "after"
      }
      continue
    }
    if (c == "{") { depth++; type[depth] = "o"; expect[depth] = "key"; key[depth] = "" }
    else if (c == "[") { depth++; type[depth] = "a"; key[depth] = "" }
    else if (c == "}" || c == "]") { if (depth > 0) depth-- }
    else if (c == ":") { if (depth > 0) expect[depth] = "value" }
    else if (c == ",") { if (depth > 0 && type[depth] == "o") { expect[depth] = "key"; key[depth] = "" } }
    else if (c != " " && c != "\t" && c != "\r" && c != "\n") { if (depth > 0) expect[depth] = "after" }
    i++
  }
  if (found) print root
}' "$dir/.apsorc" 2>/dev/null)
while :; do
  case "$root" in
    ./*) root=${root#./} ;;
    */) root=${root%/} ;;
    *) break ;;
  esac
done
[ "$root" = . ] && root=

# Is the filesystem of $dir case-insensitive? Take the exact entry name of the
# config file from ls -a, then test a case-swapped spelling that is not listed.
# If ls -a fails, treat the filesystem as case-sensitive.
fold=no
if entries=$(LC_ALL=C ls -a "${dir:-/}" 2>/dev/null); then
  name=$(printf '%s\n' "$entries" | LC_ALL=C awk 'tolower($0) == ".apsorc" { print; exit }')
  if [ -n "$name" ]; then
    swap=$(printf '%s' "$name" | LC_ALL=C tr 'a-zA-Z' 'A-Za-z')
    if ! printf '%s\n' "$entries" | LC_ALL=C awk -v n="$swap" '$0 == n { f = 1 } END { exit !f }' &&
      [ -f "$dir/$swap" ]; then
      fold=yes
    fi
  fi
fi
# On a case-insensitive filesystem, match on ASCII lower case. The message
# still shows rel as written and the canonical prefix.
mrel=$rel
mroot=$root
if [ "$fold" = yes ]; then
  mrel=$(printf '%s' "$rel" | LC_ALL=C tr 'A-Z' 'a-z')
  mroot=$(printf '%s' "$root" | LC_ALL=C tr 'A-Z' 'a-z')
fi

# The generated prefixes, and the directory that holds the matched autogen/.
gen=none
case "$mrel" in
  src/autogen/*) gen=src/ ;;
  app/autogen/*) gen=app/ ;;
  autogen/*) gen= ;;
esac
if [ "$gen" = none ] && [ -n "$root" ]; then
  case "$mrel" in "$mroot"/autogen/*) gen="$root/" ;; esac
fi
[ "$gen" = none ] && exit 0

cat >&2 <<EOF
Blocked: $rel is a generated file. apso generate overwrites the ${gen}autogen/ directory, so an edit here is lost at the next generate. Change .apsorc and run apso generate instead, and put custom code in ${gen}extensions/.
EOF
exit 2
