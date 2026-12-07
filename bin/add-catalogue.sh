# shellcheck shell=bash
# bin/add-catalogue.sh — hiveguard's list of compromised packages: the reader.
# Sourced by safe-add next to add-gate.sh, add-project.sh and add-compare.sh
# (design 16.6 c; owner decisions of 2026-12-04 and 2026-12-05: every manager
# the list has an ecosystem for, and the list is hiveguard's own), by
# bin/compromised-list (`hiveguard list`, and the checks of the shell guard)
# and by doctor's canary.
#
# The list is one folder: HIVEGUARD_COMPROMISED, or ~/.hiveguard/compromised.
#   <folder>/*.json              the developer's own files
#   <folder>/downloaded/*.json   datasets hiveguard downloads itself
#                                (`hiveguard list update`), written only by
#                                hiveguard: datadog-npm.json and
#                                datadog-pypi.json, each with a .state file
#                                (key=value: fetched, changed, entries, sha,
#                                tried, error)
# Every file: exactly one JSON value, `.entries[]` of the form {ecosystem,
# package, versions[]}; a version "*" means every version of that name. The
# list is data: it is only read with jq, nothing from it is run or handed to a
# shell, and every string taken from it has its tabs and line breaks replaced
# before awk sees it (control characters before it is printed). A resolver
# hands over its resolved tree (name, version per line) and an ecosystem; the
# packages of the tree that a file lists come back in GUARD_HITS, and safe-add
# treats each as a malicious finding. BB_CATALOG (the folder of an earlier
# release) is not read.
#
# Name and version, per ecosystem (both sides folded the same way):
#   pypi       names in PyPI's normal form (PEP 503: lowercase, every run of
#              - _ . one -); versions as written.
#   npm        names exactly (npm names are case-sensitive; a scope stays);
#              versions as written.
#   rubygems   names in lower case (rubygems.org refuses a name that differs
#              from another only in case; the list folds them so too);
#              versions as written (the check's gem versions carry no
#              platform).
#   packagist  names in lower case (Composer's own rule); a leading v of a
#              version is dropped on both sides: composer.lock writes the
#              tag (v8.1.3 or 8.1.3), and lists write both forms
#              (laravel-lang/http-statuses lists v3.4.5 and 3.12.1).
#   go         module paths exactly (they are case-sensitive); a leading v is
#              dropped on both sides (go.mod writes v1.2.3, and so do
#              lists, v1.3.3; dropping it on both sides never loses a hit).
# A listed version "*" (any version) matches every version
# of that name in the tree.
#
# Bash 3.2.

# A downloaded copy older than this many days is named in add's note and by
# doctor (the daily scan normally refreshes it every day).
HG_LIST_STALE_DAYS=7

# hg_list_dir — the list folder, absolute (HIVEGUARD_COMPROMISED, empty or
# unset: ~/.hiveguard/compromised; a relative one is taken from the folder
# hiveguard was started in).
hg_list_dir() {
  local c="${HIVEGUARD_COMPROMISED:-}"
  [ -n "$c" ] || c="$HOME/.hiveguard/compromised"
  case "$c" in /*) ;; *) c="${HG_CWD:-$PWD}/$c" ;; esac
  printf '%s\n' "$c"
}

# hg_list_config <key> — the value of <key> in hiveguard's settings file
# (HIVEGUARD_CONFIG, or ~/.hiveguard/config; key=value lines, read as data,
# the last one wins). Empty when absent.
hg_list_config() {
  local f="${HIVEGUARD_CONFIG:-$HOME/.hiveguard/config}"
  [ -f "$f" ] || return 0
  LC_ALL=C awk -v k="$1" '
    { sub(/\r$/, "") }
    index($0, k "=") == 1 { v = substr($0, length(k) + 2) }
    END { gsub(/^[ \t]+|[ \t]+$/, "", v); print v }' "$f" 2>/dev/null
}

# hg_list_download_on — 0 when hiveguard may download datasets; 1 when the
# developer switched it off: HIVEGUARD_COMPROMISED_DOWNLOAD (for one run) or
# the setting compromised_download, set to 0, off, no or false.
hg_list_download_on() {
  local v="${HIVEGUARD_COMPROMISED_DOWNLOAD:-}"
  [ -n "$v" ] || v="$(hg_list_config compromised_download)"
  case "$v" in 0|off|OFF|Off|no|NO|No|false|FALSE|False) return 1 ;; esac
  return 0
}

# hg_list_state <state file> <key> — one value of a downloaded dataset's
# state file (key=value, read as data). Empty when absent.
hg_list_state() {
  [ -f "$1" ] || return 0
  LC_ALL=C awk -v k="$2" '
    index($0, k "=") == 1 { v = substr($0, length(k) + 2) }
    END { print v }' "$1" 2>/dev/null
}

# hg_list_epoch_ok <value> — true when a state time is a plain epoch that is
# safe in $(( )): digits only, no leading zero (bash would read 08 as a bad
# octal number and fail), at most 12 digits. Anything else is an unknown time.
hg_list_epoch_ok() {
  case "$1" in ''|*[!0-9]*|0?*) return 1 ;; esac
  [ "${#1}" -le 12 ]
}

# hg_list_age <epoch> — "today", "1 day ago", "N days ago"; sets
# HG_LIST_AGE_DAYS (-1 when the time is not a number or lies ahead).
hg_list_age() {
  local t="$1" now d
  HG_LIST_AGE_DAYS=-1
  hg_list_epoch_ok "$t" || { printf 'at an unknown time\n'; return 0; }
  now="$(date +%s)"
  [ "$t" -le "$now" ] || { printf 'at an unknown time\n'; return 0; }
  d=$(( (now - t) / 86400 ))
  HG_LIST_AGE_DAYS="$d"
  case "$d" in
    0) printf 'today\n' ;;
    1) printf '1 day ago\n' ;;
    *) printf '%s days ago\n' "$d" ;;
  esac
}

# _hg_cat_files — the files of the list: the developer's own (*.json at the
# top of the folder) and the downloaded ones (downloaded/*.json). Sets
# _HG_CAT_FILES, HG_CAT_DIR (absolute), HG_CAT_SHOWN (printable),
# HG_CAT_NOWN (own files) and HG_CAT_NDL (downloaded files); 1 with
# HG_CAT_WHY when there is nothing to read.
_hg_cat_files() {
  local c f
  _HG_CAT_FILES=(); HG_CAT_NOWN=0; HG_CAT_NDL=0; HG_CAT_WHY=""
  c="$(hg_list_dir)"
  HG_CAT_DIR="$c"
  HG_CAT_SHOWN="${c//[[:cntrl:]]/?}"
  if [ ! -d "$c" ]; then
    HG_CAT_WHY="there is no list folder at $HG_CAT_SHOWN yet: run \`hiveguard list update\`, or put your own files there"
    return 1
  fi
  if [ ! -r "$c" ] || [ ! -x "$c" ]; then
    HG_CAT_WHY="the list folder $HG_CAT_SHOWN could not be read"; return 1
  fi
  for f in "$c"/*.json; do
    if [ -e "$f" ] || [ -L "$f" ]; then _HG_CAT_FILES+=("$f"); HG_CAT_NOWN=$((HG_CAT_NOWN + 1)); fi
  done
  if [ -d "$c/downloaded" ]; then
    if [ ! -r "$c/downloaded" ] || [ ! -x "$c/downloaded" ]; then
      HG_CAT_WHY="the folder $HG_CAT_SHOWN/downloaded could not be read"; return 1
    fi
    for f in "$c"/downloaded/*.json; do
      if [ -e "$f" ] || [ -L "$f" ]; then _HG_CAT_FILES+=("$f"); HG_CAT_NDL=$((HG_CAT_NDL + 1)); fi
    done
  fi
  if [ "${#_HG_CAT_FILES[@]}" -eq 0 ]; then
    HG_CAT_WHY="the list in $HG_CAT_SHOWN is empty: run \`hiveguard list update\`, or put your own files there"
    return 1
  fi
  return 0
}

# _hg_cat_label <file> — how a hit names the file it came from: a downloaded
# dataset by its name, one of the developer's own files by its path.
_hg_cat_label() {
  case "$1" in
    "$HG_CAT_DIR"/downloaded/datadog-*.json) printf 'the Datadog dataset\n' ;;
    *) printf '%s\n' "${1//[[:cntrl:]]/?}" ;;
  esac
}

# hg_cat_src <ecosystem> — the sources behind a note, after _hg_cat_files:
# own files and, for the ecosystems the Datadog dataset has (npm, pypi), its
# age. Sets HG_CAT_SRC.
hg_cat_src() {
  local w=files st age
  [ "${HG_CAT_NOWN:-0}" = 1 ] && w=file
  HG_CAT_SRC="${HG_CAT_NOWN:-0} own $w"
  case "$1" in
    npm|pypi)
      st="$HG_CAT_DIR/downloaded/datadog-$1.state"
      if [ -f "$HG_CAT_DIR/downloaded/datadog-$1.json" ]; then
        age="$(hg_list_age "$(hg_list_state "$st" fetched)")"
        HG_CAT_SRC="$HG_CAT_SRC, the Datadog dataset downloaded $age"
      else
        HG_CAT_SRC="$HG_CAT_SRC, the Datadog dataset not downloaded"
      fi ;;
  esac
  return 0
}

# hg_cat_extra <ecosystem> — the notes that go with the list's note, once per
# run: BB_CATALOG set (no longer read); for npm and pypi, a Datadog dataset
# that is missing or older than HG_LIST_STALE_DAYS, and downloading switched
# off. Sets HG_CAT_EXTRA (possibly empty).
hg_cat_extra() {
  local c st age t off=""
  HG_CAT_EXTRA=()
  c="$(hg_list_dir)"
  if [ -n "${BB_CATALOG:-}" ]; then
    HG_CAT_EXTRA+=("note: BB_CATALOG is set but no longer read; hiveguard's list of compromised packages is in ${c//[[:cntrl:]]/?} (HIVEGUARD_COMPROMISED moves it)")
  fi
  case "$1" in npm|pypi) ;; *) return 0 ;; esac
  hg_list_download_on || off=" (downloading is switched off: compromised_download in ${HIVEGUARD_CONFIG:-$HOME/.hiveguard/config})"
  st="$c/downloaded/datadog-$1.state"
  if [ ! -f "$c/downloaded/datadog-$1.json" ]; then
    if [ -n "$off" ]; then
      HG_CAT_EXTRA+=("note: the Datadog dataset for $1 is not on the list$off")
    else
      HG_CAT_EXTRA+=("note: the Datadog dataset for $1 has not been downloaded yet: run \`hiveguard list update\`")
    fi
    return 0
  fi
  t="$(hg_list_state "$st" fetched)"
  age="$(hg_list_age "$t")"
  hg_list_age "$t" >/dev/null   # HG_LIST_AGE_DAYS in this shell
  if [ "$HG_LIST_AGE_DAYS" -lt 0 ] || [ "$HG_LIST_AGE_DAYS" -gt "$HG_LIST_STALE_DAYS" ]; then
    HG_CAT_EXTRA+=("note: hiveguard's copy of the Datadog dataset for $1 was downloaded $age: run \`hiveguard list update\`$off")
  fi
  return 0
}

# _hg_pep440_awk — the text of an awk function pep440(v): v in PEP 440's
# normal form where that is exact (case; a leading v; leading zeros of each
# number; the - _ . separators around a pre-, post- or dev-release; the
# spellings alpha beta c pre preview rev r; an implicit number 0; a local
# part's separators; trailing zeros of the release, as PEP 440 compares
# releases zero-padded: 1, 1.0 and 1.00.0 are all 1, 1.0.0rc1 is 1rc1), or ""
# when v is not a PEP 440 version. Used on both sides of a comparison, never
# shown. No numeric conversion (large numbers stay text).
_hg_pep440_awk() {
  printf '%s\n' '
function _p4n(x) { sub(/^0+/, "", x); return (x == "") ? "0" : x }
function pep440(v,   s, o, e, i, n, a, l, num, loc) {
  s = tolower(v); o = ""
  if (substr(s, 1, 1) == "v") s = substr(s, 2)
  loc = ""
  if (i = index(s, "+")) {
    loc = substr(s, i + 1); s = substr(s, 1, i - 1)
    if (loc !~ /^[a-z0-9]+([-_.][a-z0-9]+)*$/) return ""
    n = split(loc, a, /[-_.]/); loc = ""
    for (i = 1; i <= n; i++) loc = loc (i > 1 ? "." : "") (a[i] ~ /^[0-9]+$/ ? _p4n(a[i]) : a[i])
  }
  if (match(s, /^[0-9]+!/)) { e = _p4n(substr(s, 1, RLENGTH - 1)); s = substr(s, RLENGTH + 1); if (e != "0") o = e "!" }
  if (!match(s, /^[0-9]+(\.[0-9]+)*/)) return ""
  n = split(substr(s, 1, RLENGTH), a, "."); s = substr(s, RLENGTH + 1)
  for (i = 1; i <= n; i++) a[i] = _p4n(a[i])
  while (n > 1 && a[n] == "0") n--
  for (i = 1; i <= n; i++) o = o (i > 1 ? "." : "") a[i]
  if (match(s, /^[-_.]?(alpha|beta|preview|pre|rc|a|b|c)([-_.]?[0-9]+)?/)) {
    l = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1)
    num = l; gsub(/[^0-9]/, "", num); gsub(/[^a-z]/, "", l)
    if (l == "alpha") l = "a"; else if (l == "beta") l = "b"; else if (l == "c" || l == "pre" || l == "preview") l = "rc"
    o = o l _p4n(num)
  }
  if (match(s, /^-[0-9]+/)) { o = o ".post" _p4n(substr(s, 2, RLENGTH - 1)); s = substr(s, RLENGTH + 1) }
  else if (match(s, /^[-_.]?(post|rev|r)([-_.]?[0-9]+)?/)) {
    num = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1); gsub(/[^0-9]/, "", num)
    o = o ".post" _p4n(num)
  }
  if (match(s, /^[-_.]?dev([-_.]?[0-9]+)?/)) {
    num = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1); gsub(/[^0-9]/, "", num)
    o = o ".dev" _p4n(num)
  }
  if (s != "") return ""
  return (loc == "") ? o : o "+" loc
}'
}

# _hg_cat_rules <ecosystem> — "<name fold> <version fold>" or 1.
_hg_cat_rules() {
  case "$1" in
    pypi) printf 'pep503 pep440\n' ;;
    npm) printf 'exact exact\n' ;;
    rubygems) printf 'lower exact\n' ;;
    packagist) printf 'lower v\n' ;;
    go) printf 'exact v\n' ;;
    *) return 1 ;;
  esac
}

# _hg_cat_jq — the program that reads one file of the list: "E" per entry of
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
def flat: gsub("[\u0000-\u001f\u007f]"; "?");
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

# hg_cat_check <ecosystem> <tree> <dir> — the tree against the list.
# <tree>: one "name<TAB>version" per line, as the resolver has them (empty or
# missing: the tree could not be listed; a version "*" asks only whether
# every version of the name is listed); <dir>: a private folder for the work
# files (cat-*). Sets GUARD_HITS — one "name@version<TAB>source" per pair of
# the tree that a file lists (name and version as the tree has them), with
# the first such file (a downloaded dataset by its name, an own file by its
# path) — and:
#   HG_CAT_OK     1 when every file could be read and the list has at least
#                 one entry for the ecosystem (the list counts as consulted),
#                 0 when not (a list with no entries for it checks nothing);
#   HG_CAT_WHY    when not: the reason, to be put in parentheses;
#   HG_CAT_N      the entries of the ecosystem in the files that could be read;
#   HG_CAT_SHOWN  the list folder as it may be printed;
#   HG_CAT_ECO    the ecosystem.
# A list that cannot be read never stops the run and never counts as
# consulted; a hit from a file that could be read still counts. A downloaded
# dataset of another ecosystem (downloaded/datadog-<other>.json) is not read:
# it has no entries for this one, and the npm file is large. What jq read is
# kept (_HG_CAT_OUT) for hg_cat_lookup, so one guard step reads each file
# once. Always 0.
hg_cat_check() {
  local eco="$1" tree="$2" d="$3" f n=0 k v bad="" seen=" " rules nf vf i=0
  GUARD_HITS=(); _HG_CAT_OUT=(); _HG_CAT_OUT_ECO=""
  HG_CAT_OK=0; HG_CAT_WHY=""; HG_CAT_N=0; HG_CAT_SHOWN=""; HG_CAT_ECO="$eco"
  _hg_cat_files || return 0
  rules="$(_hg_cat_rules "$eco")" || { HG_CAT_WHY="internal: no list ecosystem $eco"; return 0; }
  nf="${rules% *}"; vf="${rules#* }"
  # The tree: name and version folded, then the pair as the tree has it.
  if [ -z "$tree" ] || [ ! -f "$tree" ] || [ ! -d "$d" ] \
     || ! LC_ALL=C awk -F'\t' -v nf="$nf" -v vf="$vf" "$(_hg_pep440_awk)"'
            NF >= 2 { k = $1; v = $2
                      if (nf != "exact") { k = tolower(k); if (nf == "pep503") gsub(/[-_.]+/, "-", k) }
                      if (vf == "v") sub(/^[vV]/, "", v)
                      if (vf == "pep440" && v != "*") { c = pep440(v); if (c != "") v = c }
                      gsub(/[\001-\037\177]/, "?", k); gsub(/[\001-\037\177]/, "?", v)
                      print k "\t" v "\t" $1 "@" $2 }' "$tree" > "$d/cat-tree.tsv" 2>/dev/null; then
    HG_CAT_WHY="internal: the checked versions could not be listed"; return 0
  fi
  # A first line without tabs, which the matching skips: an empty tree never
  # makes awk (NR == FNR) take the list's lines for the tree's, and no entry
  # can match it (the tree's lines always have three fields).
  { printf 'hiveguard-tree\n'; cat "$d/cat-tree.tsv"; } > "$d/cat-tree2.tsv" && mv "$d/cat-tree2.tsv" "$d/cat-tree.tsv" \
    || { HG_CAT_WHY="internal: the checked versions could not be listed"; return 0; }
  for f in "${_HG_CAT_FILES[@]}"; do
    # downloaded/: only the dataset of this ecosystem (datadog-<eco>.json)
    case "$f" in
      "$HG_CAT_DIR"/downloaded/*) [ "${f##*/}" = "datadog-$eco.json" ] || continue ;;
    esac
    i=$((i + 1))
    if ! jq -n -r --arg eco "$eco" --arg nf "$nf" --arg vf "$vf" "$(_hg_cat_jq)" "$f" > "$d/cat-one.$i.txt" 2>/dev/null \
       || ! LC_ALL=C awk -F'\t' -v vf="$vf" "$(_hg_pep440_awk)"'
              NR == FNR { if (NF < 3) next
                          p[$1 SUBSEP $2] = ($1 SUBSEP $2) in p ? p[$1 SUBSEP $2] "\n" $3 : $3
                          a[$1] = ($1 in a) ? a[$1] "\n" $3 : $3; next }
              $1 == "E" { e++; next }
              $1 == "V" { v = $3; if (vf == "pep440") { c = pep440(v); if (c != "") v = c }
                          if (($2 SUBSEP v) in p) { m = split(p[$2 SUBSEP v], h, "\n"); for (i = 1; i <= m; i++) print "H\t" h[i] }
                          next }
              $1 == "A" && ($2 in a) { m = split(a[$2], h, "\n"); for (i = 1; i <= m; i++) print "H\t" h[i]; next }
              END { print "N\t" (e + 0) }' "$d/cat-tree.tsv" "$d/cat-one.$i.txt" > "$d/cat-hits.txt" 2>/dev/null; then
      [ -n "$bad" ] || bad="${f//[[:cntrl:]]/?}"
      continue
    fi
    _HG_CAT_OUT+=("$d/cat-one.$i.txt")
    while IFS=$'\t' read -r k v; do
      case "$k" in
        N) case "$v" in ''|*[!0-9]*) ;; *) n=$((n + v)) ;; esac ;;
        H) case "$seen" in *" $v "*) continue ;; esac
           seen="$seen$v "
           GUARD_HITS+=("$v"$'\t'"$(_hg_cat_label "$f")") ;;
      esac
    done < "$d/cat-hits.txt"
  done
  HG_CAT_N="$n"
  _HG_CAT_OUT_ECO="$eco"
  if [ -n "$bad" ]; then
    HG_CAT_WHY="$bad could not be read: not valid JSON, or not in the list's form"; return 0
  fi
  if [ "$n" = 0 ]; then
    HG_CAT_WHY="hiveguard's list has no entries for $eco"; return 0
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
    hg_cat_src "${HG_CAT_ECO:-}"
    HG_CAT_NOTE="note: hiveguard compared the checked versions with its list of compromised packages (${HG_CAT_N:-0} $w for $1 in ${HG_CAT_SHOWN:-}: $HG_CAT_SRC)"
  else
    HG_CAT_NOTE="note: hiveguard's list of compromised packages was not consulted (${HG_CAT_WHY:-internal: no reason was given})"
  fi
  return 0
}

# hg_cat_lookup <ecosystem> <names> <dir> — the listed versions of names
# asked for without an exact version (the shell guard: `npm install foo`).
# <names>: one name per line. After a hg_cat_check that read the list. Sets
# HG_CAT_SOME — one "name<TAB>version, version, …" per name of which some
# versions are listed (name as asked; at most 5 versions shown, then "…").
# Reuses what the hg_cat_check of the same ecosystem read (no second jq
# pass). Always 0; a file that cannot be read adds nothing.
hg_cat_lookup() {
  local eco="$1" names="$2" d="$3" rules nf k v
  HG_CAT_SOME=()
  rules="$(_hg_cat_rules "$eco")" || return 0
  nf="${rules% *}"
  [ -s "$names" ] || return 0
  [ "${_HG_CAT_OUT_ECO:-}" = "$eco" ] && [ "${#_HG_CAT_OUT[@]}" -gt 0 ] || return 0
  LC_ALL=C awk -F'\t' -v nf="$nf" '
    NR == FNR { if ($0 == "") next; k = $0
                if (nf != "exact") { k = tolower(k); if (nf == "pep503") gsub(/[-_.]+/, "-", k) }
                want[k] = $0; next }
    $1 == "V" && ($2 in want) && !(($2 SUBSEP $3) in dup) {
      dup[$2 SUBSEP $3] = 1; c[$2]++
      if (c[$2] <= 5) l[$2] = ($2 in l) ? l[$2] ", " $3 : $3
      else if (c[$2] == 6) l[$2] = l[$2] ", …" }
    END { for (k in l) print want[k] "\t" l[k] }' "$names" "${_HG_CAT_OUT[@]}" > "$d/cat-some.txt" 2>/dev/null || return 0
  while IFS=$'\t' read -r k v; do
    [ -n "$k" ] && HG_CAT_SOME+=("${k//[[:cntrl:]]/?}"$'\t'"${v//[[:cntrl:]]/?}")
  done < "$d/cat-some.txt"
  return 0
}

# hg_cat_eco <manager> — "<ecosystem> <label>" for the managers whose tree
# safe-add compares itself (pip's resolver does its own, with its own note;
# cargo: the list has no ecosystem for crates, so it is not compared). 1
# when none.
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
