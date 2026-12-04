# shellcheck shell=bash
# bin/add-catalogue.sh — sourced by safe-add next to add-gate.sh, add-project.sh
# and add-compare.sh (design 16.6 c; owner decision of 2026-12-04: every
# manager the guard's catalogue has an ecosystem for, not only pip).
#
# The bumblebee guard's catalogue of known-compromised packages: the folder
# BB_CATALOG names (empty or unset: the guard's default,
# ~/bumblebee-src/threat_intel), every *.json in it, `.entries[]` of the form
# {ecosystem, package, versions[]} (schema 0.2.0). The catalogue is data: it is
# only read with jq, nothing from it is run or handed to a shell, and every
# string taken from it has its tabs and line breaks replaced before awk sees
# it. A resolver hands over its resolved tree (name, version per line) and an
# ecosystem; the packages of the tree that a file lists come back in
# GUARD_HITS, and safe-add treats each as a malicious finding.
#
# Name and version, per ecosystem (both sides folded the same way):
#   pypi       names in PyPI's normal form (PEP 503: lowercase, every run of
#              - _ . one -); versions as written.
#   npm        names exactly (npm names are case-sensitive; a scope stays);
#              versions as written.
#   rubygems   names in lower case (rubygems.org refuses a name that differs
#              from another only in case; the guard folds them so too);
#              versions as written (the check's gem versions carry no
#              platform).
#   packagist  names in lower case (Composer's own rule); a leading v of a
#              version is dropped on both sides: composer.lock writes the
#              tag (v8.1.3 or 8.1.3), and the catalogue writes both forms
#              (laravel-lang/http-statuses lists v3.4.5 and 3.12.1).
#   go         module paths exactly (they are case-sensitive); a leading v is
#              dropped on both sides (go.mod writes v1.2.3, the catalogue
#              does too, v1.3.3; dropping it on both sides never loses a hit).
# A catalogue version "*" (schema 0.2.0: any version) matches every version
# of that name in the tree.
#
# Bash 3.2.

# _hg_cat_rules <ecosystem> — "<name fold> <version fold>" or 1.
_hg_cat_rules() {
  case "$1" in
    pypi) printf 'pep503 exact\n' ;;
    npm) printf 'exact exact\n' ;;
    rubygems) printf 'lower exact\n' ;;
    packagist) printf 'lower v\n' ;;
    go) printf 'exact v\n' ;;
    *) return 1 ;;
  esac
}

# _hg_cat_jq — the program that reads one catalogue file: "E" per entry of
# the ecosystem ($eco), then "V<TAB>name<TAB>version" per listed version, or
# "A<TAB>name" for "*", names and versions folded ($nf, $vf). Exactly one
# JSON value per file; `.entries`, when present, a list; an entry of the
# ecosystem with a string package and a list of string versions. Anything
# else is an error: the file could not be read. Entries of other ecosystems
# are not looked at. Kept in a function, so that its text is part of the
# helpers safe-add makes read-only.
_hg_cat_jq() {
  printf '%s' '
def nfold: if $nf == "exact" then . elif $nf == "lower" then ascii_downcase
           else ascii_downcase | gsub("[-_.]+"; "-") end;
def vfold: if $vf == "v" then sub("^[vV]"; "") else . end;
def flat: gsub("[\\t\\n\\r]"; " ");
[inputs] | if length != 1 then error("not one value") else .[0] end
  | if ((.entries // []) | type) != "array" then error("entries") else . end
  | (.entries // [])[]
  | select(type == "object")
  | select(((.ecosystem | strings | ascii_downcase) // "") == $eco)
  | if (.package | type) != "string" or ((.versions // []) | type) != "array"
       or ([(.versions // [])[] | type] - ["string"] | length) > 0
    then error("entry") else . end
  | "E",
    ((.package | nfold | flat) as $n
     | (.versions // [])[]
     | if . == "*" then "A\t\($n)" else "V\t\($n)\t\(vfold | flat)" end)'
}

# hg_cat_check <ecosystem> <tree> <dir> — the tree against the catalogue.
# <tree>: one "name<TAB>version" per line, as the resolver has them (empty or
# missing: the tree could not be listed); <dir>: a private folder for the
# work files (cat-*). Sets GUARD_HITS — one "name@version<TAB>file" per pair
# of the tree that a file lists (name and version as the tree has them), with
# the first such file — and:
#   HG_CAT_OK     1 when every file could be read (the catalogue counts as
#                 consulted), 0 when not;
#   HG_CAT_WHY    when not: the reason, to be put in parentheses;
#   HG_CAT_N      the entries of the ecosystem in the files that could be read;
#   HG_CAT_SHOWN  the catalogue folder as it may be printed.
# A catalogue that cannot be read never stops the run and never counts as
# consulted; a hit from a file that could be read still counts. Always 0.
hg_cat_check() {
  local eco="$1" tree="$2" d="$3" c="${BB_CATALOG:-}" f n=0 k v bad="" seen=" " rules nf vf
  local -a files=()
  GUARD_HITS=()
  HG_CAT_OK=0; HG_CAT_WHY=""; HG_CAT_N=0; HG_CAT_SHOWN=""
  [ -n "$c" ] || c="$HOME/bumblebee-src/threat_intel"
  case "$c" in /*) ;; *) c="${HG_CWD:-$PWD}/$c" ;; esac
  HG_CAT_SHOWN="${c//[[:cntrl:]]/?}"
  if [ ! -d "$c" ]; then
    HG_CAT_WHY="there is no catalogue folder at $HG_CAT_SHOWN"; return 0
  fi
  if [ ! -r "$c" ] || [ ! -x "$c" ]; then
    HG_CAT_WHY="the catalogue folder $HG_CAT_SHOWN could not be read"; return 0
  fi
  for f in "$c"/*.json; do
    if [ -e "$f" ] || [ -L "$f" ]; then files+=("$f"); fi
  done
  if [ "${#files[@]}" -eq 0 ]; then
    HG_CAT_WHY="$HG_CAT_SHOWN holds no catalogue files, *.json"; return 0
  fi
  rules="$(_hg_cat_rules "$eco")" || { HG_CAT_WHY="internal: no catalogue ecosystem $eco"; return 0; }
  nf="${rules% *}"; vf="${rules#* }"
  # The tree: name and version folded, then the pair as the tree has it.
  if [ -z "$tree" ] || [ ! -f "$tree" ] || [ ! -d "$d" ] \
     || ! LC_ALL=C awk -F'\t' -v nf="$nf" -v vf="$vf" '
            NF >= 2 { k = $1; v = $2
                      if (nf != "exact") { k = tolower(k); if (nf == "pep503") gsub(/[-_.]+/, "-", k) }
                      if (vf == "v") sub(/^[vV]/, "", v)
                      print k "\t" v "\t" $1 "@" $2 }' "$tree" > "$d/cat-tree.tsv" 2>/dev/null; then
    HG_CAT_WHY="internal: the checked versions could not be listed"; return 0
  fi
  for f in "${files[@]}"; do
    if ! jq -n -r --arg eco "$eco" --arg nf "$nf" --arg vf "$vf" "$(_hg_cat_jq)" "$f" > "$d/cat-one.txt" 2>/dev/null \
       || ! LC_ALL=C awk -F'\t' '
              NR == FNR { p[$1 SUBSEP $2] = ($1 SUBSEP $2) in p ? p[$1 SUBSEP $2] "\n" $3 : $3
                          a[$1] = ($1 in a) ? a[$1] "\n" $3 : $3; next }
              $1 == "E" { e++; next }
              $1 == "V" && (($2 SUBSEP $3) in p) { m = split(p[$2 SUBSEP $3], h, "\n"); for (i = 1; i <= m; i++) print "H\t" h[i]; next }
              $1 == "A" && ($2 in a) { m = split(a[$2], h, "\n"); for (i = 1; i <= m; i++) print "H\t" h[i]; next }
              END { print "N\t" (e + 0) }' "$d/cat-tree.tsv" "$d/cat-one.txt" > "$d/cat-hits.txt" 2>/dev/null; then
      [ -n "$bad" ] || bad="${f//[[:cntrl:]]/?}"
      continue
    fi
    while IFS=$'\t' read -r k v; do
      case "$k" in
        N) case "$v" in ''|*[!0-9]*) ;; *) n=$((n + v)) ;; esac ;;
        H) case "$seen" in *" $v "*) continue ;; esac
           seen="$seen$v "
           GUARD_HITS+=("$v"$'\t'"${f//[[:cntrl:]]/?}") ;;
      esac
    done < "$d/cat-hits.txt"
  done
  HG_CAT_N="$n"
  if [ -n "$bad" ]; then
    HG_CAT_WHY="$bad could not be read: not valid JSON, or not in the catalogue's form"; return 0
  fi
  HG_CAT_OK=1
  return 0
}

# hg_cat_note <label> — the note line for a resolver other than pip's (pip
# keeps its own wording about `python -m pip`), after hg_cat_check. Sets
# HG_CAT_NOTE.
hg_cat_note() {
  local w=entries
  if [ "${HG_CAT_OK:-0}" = 1 ]; then
    [ "${HG_CAT_N:-0}" = 1 ] && w=entry
    HG_CAT_NOTE="note: hiveguard compared the checked versions with the bumblebee guard's catalogue of compromised packages (${HG_CAT_N:-0} $w for $1 in ${HG_CAT_SHOWN:-})"
  else
    HG_CAT_NOTE="note: the bumblebee guard's catalogue of compromised packages was not consulted (${HG_CAT_WHY:-internal: no reason was given})"
  fi
  return 0
}

# hg_cat_eco <manager> — "<ecosystem> <label>" for the managers whose tree
# safe-add compares itself (pip's resolver does its own, with its own note;
# cargo has no ecosystem in the catalogue's schema 0.2.0: its crates are kept
# outside `.entries`, so it is not compared). 1 when none.
hg_cat_eco() {
  case "$1" in
    npm|pnpm|yarn|bun) printf 'npm npm\n' ;;
    gem) printf 'rubygems RubyGems\n' ;;
    composer) printf 'packagist Packagist\n' ;;
    go) printf 'go Go\n' ;;
    uv) printf 'pypi Python\n' ;;
    *) return 1 ;;
  esac
}

# hg_cat_tree <out> — the pairs of the tree the gate scans: every file of
# TREE_LOCKS read by its name, "name<TAB>version" per line into <out>. The
# lockfiles of the comparison after the install (package-lock.json,
# npm-shrinkwrap.json, pnpm-lock.yaml, yarn.lock, bun.lock, uv.lock,
# composer.lock) with its readers (registry packages only: an entry from git,
# a folder or an archive has no registry name and version to look up);
# requirements.txt (uv's tool form); the Gemfile.lock gem's resolver writes
# ("    name (version)" under specs:); a go.mod (its require lines). 1 when a
# file cannot be read or has another name: the tree could not be listed.
hg_cat_tree() {
  local out="$1" f b i=0
  : > "$out" || return 1
  [ "${#TREE_LOCKS[@]}" -gt 0 ] || return 1
  for f in "${TREE_LOCKS[@]}"; do
    i=$((i + 1)); b="$(basename "$f")"
    case "$b" in
      package-lock.json|npm-shrinkwrap.json|pnpm-lock.yaml|yarn.lock|bun.lock|uv.lock|composer.lock)
        hg_cmp_read "$f" "$b" "$out.$i" || return 1 ;;
      requirements.txt)
        hg_cat_tree_req "$f" "$out.$i" || return 1 ;;
      Gemfile.lock)
        LC_ALL=C awk '
          /^  specs:$/ { s = 1; next }
          /^[^ ]/ { s = 0 }
          s && /^    [^ ]+ \([^ ()]+\)$/ { n = $1; v = $2; gsub(/[()]/, "", v); print n "\t" v }' \
          "$f" > "$out.$i" 2>/dev/null || return 1 ;;
      go.mod)
        LC_ALL=C awk '
          { sub(/\r$/, ""); l = $0; sub(/[ \t]*\/\/.*$/, "", l); sub(/^[ \t]+/, "", l); sub(/[ \t]+$/, "", l) }
          inb && l == ")" { inb = 0; next }
          inb { if (split(l, a, /[ \t]+/) == 2) print a[1] "\t" a[2]; next }
          l == "require (" { inb = 1; next }
          { k = split(l, a, /[ \t]+/); if (a[1] == "require" && k == 3) print a[2] "\t" a[3] }' \
          "$f" > "$out.$i" 2>/dev/null || return 1 ;;
      *) return 1 ;;
    esac
    cat "$out.$i" >> "$out" || return 1
  done
  return 0
}

# hg_cat_tree_req <requirements> <out> — "name==version" lines (extras
# dropped; comments and blank lines skipped) → "name<TAB>version" lines.
# 1 when the file cannot be read.
hg_cat_tree_req() {
  [ -f "$1" ] || return 1
  LC_ALL=C awk '
    /^[ \t]*(#|$)/ { next }
    { i = index($0, "=="); if (!i) next
      m = substr($0, 1, i - 1); sub(/\[.*$/, "", m); sub(/[ \t]+$/, "", m)
      v = substr($0, i + 2); sub(/[ \t;].*$/, "", v)
      print m "\t" v }' "$1" > "$2" 2>/dev/null
}
