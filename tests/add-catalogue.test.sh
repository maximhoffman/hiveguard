#!/usr/bin/env bash
# tests/add-catalogue.test.sh — bin/add-catalogue.sh: the checked tree against
# hiveguard's list of compromised packages, per ecosystem (design 16.6 c). The
# functions are sourced from the sandbox copy and run on fixture list folders
# written here (own files at the top, downloaded/ for the Datadog dataset); no
# manager, no scanner, no network.
#
# Usage: bash tests/add-catalogue.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

# shellcheck disable=SC1091
. "$SB/bin/add-catalogue.sh"

CAT="$SB/cat"; W="$SB/work"; mkdir -p "$W"
fresh_cat() { rm -rf "$CAT"; mkdir -p "$CAT"; export HIVEGUARD_COMPROMISED="$CAT"; }
entry() {  # ecosystem package version… → one entry (JSON)
  local e="$1" p="$2"; shift 2
  jq -cn --arg e "$e" --arg p "$p" '{ecosystem: $e, package: $p, versions: $ARGS.positional}' --args "$@"
}
cat_file() {  # file entry… → $CAT/<file>
  local f="$1"; shift
  jq -n '{schema_version: "0.2.0", entries: $ARGS.positional | map(fromjson)}' --args "$@" > "$CAT/$f"
}
tree() { printf '%s\n' "$@" | tr ' ' '\t' > "$W/tree"; }  # "name version"…
# run <eco> — hits as "pair:file-basename" joined by spaces (a downloaded
# dataset's label is "the Datadog dataset")
run() {
  local h out=""
  hg_cat_check "$1" "$W/tree" "$W"
  for h in ${GUARD_HITS[@]+"${GUARD_HITS[@]}"}; do
    out="$out ${h%%$'\t'*}:$(basename "${h#*$'\t'}")"
  done
  HITS="${out# }"
}

# --- pypi ------------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry pypi Charset_Normalizer 3.5.3)" "$(entry npm requests 2.0)"
tree "charset.normalizer 3.5.3" "requests 2.0"
run pypi
check "pypi: PEP 503 on both sides, the tree's spelling" "charset.normalizer@3.5.3:a.json" "$HITS"
check "pypi: consulted, 1 entry" "1 1" "$HG_CAT_OK $HG_CAT_N"
cat_file a.json "$(entry pypi requests v2.0)"
run pypi
check "pypi: PEP 440 spellings on both sides (v2.0 is 2.0)" "requests@2.0:a.json" "$HITS"
cat_file a.json "$(entry pypi requests 2.0RC1)" "$(entry pypi six 1.0.foo)"
tree "requests 02.0-c.1" "six 1.0.Foo"
run pypi
check "pypi: 2.0RC1 is 02.0-c.1; a version that is not PEP 440 only as written" "requests@02.0-c.1:a.json" "$HITS"

# --- npm -------------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry npm @Scope/Pkg 1.2.3)" "$(entry npm left-pad 1.3.0)" "$(entry npm lodash v4.17.21)"
tree "@Scope/Pkg 1.2.3" "Left-Pad 1.3.0" "lodash 4.17.21" "@scope/pkg 1.2.3"
run npm
check "npm: exact names (scope and case kept), versions as written" "@Scope/Pkg@1.2.3:a.json" "$HITS"
check "npm: 3 entries" 3 "$HG_CAT_N"

# --- rubygems --------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry rubygems AAAResultFetchX 0.0.1)" "$(entry rubygems rails v7.0.0)"
tree "aaaresultfetchx 0.0.1" "rails 7.0.0"
run rubygems
check "rubygems: names in lower case, versions as written" "aaaresultfetchx@0.0.1:a.json" "$HITS"

# --- packagist -------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry packagist laravel-lang/http-statuses v3.4.5 3.12.1)" "$(entry packagist Laravel-Lang/Lang 15.29.5)"
tree "laravel-lang/http-statuses 3.4.5" "laravel-lang/http-statuses v3.12.1" "laravel-lang/lang v15.29.5" "laravel-lang/http-statuses 3.4.50"
run packagist
check "packagist: lower-case names; a leading v matches both spellings" \
  "laravel-lang/http-statuses@3.4.5:a.json laravel-lang/http-statuses@v3.12.1:a.json laravel-lang/lang@v15.29.5:a.json" "$HITS"

# --- go --------------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry go github.com/shopsprint/decimal v1.3.3)" "$(entry go github.com/verana-labs/verana-blockchain 0.10.1-dev.20)"
tree "github.com/shopsprint/decimal v1.3.3" "github.com/verana-labs/verana-blockchain v0.10.1-dev.20" "github.com/ShopSprint/decimal v1.3.3"
run go
check "go: exact module paths; v on one side only still matches" \
  "github.com/shopsprint/decimal@v1.3.3:a.json github.com/verana-labs/verana-blockchain@v0.10.1-dev.20:a.json" "$HITS"

# --- "*" -------------------------------------------------------------------------
fresh_cat
cat_file a.json "$(entry npm evil '*')" "$(entry go example.com/m '*')"
tree "evil 1.0.0" "evil 2.0.0" "evil-x 1.0.0"
run npm
check "\"*\": every version of that name" "evil@1.0.0:a.json evil@2.0.0:a.json" "$HITS"
tree "example.com/m v0.1.0"
run go
check "\"*\" in go" "example.com/m@v0.1.0:a.json" "$HITS"

# --- first file wins; a broken file; not consulted ----------------------------------
fresh_cat
cat_file a.json "$(entry npm evil 1.0.0)"
cat_file b.json "$(entry npm evil 1.0.0)"
printf 'not json\n' > "$CAT/c.json"
tree "evil 1.0.0"
run npm
check "a pair in two files: once, the first file" "evil@1.0.0:a.json" "$HITS"
check "a broken file: not consulted, named" "0|$CAT/c.json could not be read: not valid JSON, or not in the list's form" "$HG_CAT_OK|$HG_CAT_WHY"
hg_cat_note npm
check "the not-consulted note" "note: hiveguard's list of compromised packages was not consulted ($CAT/c.json could not be read: not valid JSON, or not in the list's form)" "$HG_CAT_NOTE"
rm -f "$CAT/c.json"
run npm; hg_cat_note npm
check "the consulted note (2 entries, sources and age)" "note: hiveguard compared the checked versions with its list of compromised packages (2 entries for npm in $CAT: 2 own files, the Datadog dataset not downloaded)" "$HG_CAT_NOTE"
export HIVEGUARD_COMPROMISED="$SB/nope"
run npm
check "no folder: not consulted, no hits, says how to fill it" "0||there is no list folder at $SB/nope yet: run \`hiveguard list update\`, or put your own files there" "$HG_CAT_OK|$HITS|$HG_CAT_WHY"
mkdir -p "$SB/nope/downloaded"
run npm
check "an empty folder: a clear note, not a stop" "0||the list in $SB/nope is empty: run \`hiveguard list update\`, or put your own files there" "$HG_CAT_OK|$HITS|$HG_CAT_WHY"
rm -rf "$SB/nope"
fresh_cat
cat_file a.json "$(entry npm evil 1.0.0)"
hg_cat_check npm "" "$W"
check "no tree: not consulted" "0|internal: the checked versions could not be listed" "$HG_CAT_OK|$HG_CAT_WHY"
check "an ecosystem without rules (cargo)" 1 "$(_hg_cat_rules cargo >/dev/null; echo $?)"

# --- the default folder; downloaded/; labels ----------------------------------------
unset HIVEGUARD_COMPROMISED
check "default folder: ~/.hiveguard/compromised" "$HOME/.hiveguard/compromised" "$(hg_list_dir)"
check "a relative HIVEGUARD_COMPROMISED is taken from the start folder" "/x/y/rel" "$(HG_CWD=/x/y HIVEGUARD_COMPROMISED=rel hg_list_dir)"
CAT="$HOME/.hiveguard/compromised"
fresh_cat; unset HIVEGUARD_COMPROMISED
mkdir -p "$CAT/downloaded"
cat_file own.json "$(entry npm evil 1.0.0)"
cat_file downloaded/datadog-npm.json "$(entry npm @bad/pkg '*')" "$(entry npm evil 1.0.0)" "$(entry npm some 1.0.0 2.0.0)"
printf 'fetched=%s\nchanged=%s\nentries=3\n' "$(date +%s)" "$(date +%s)" > "$CAT/downloaded/datadog-npm.state"
tree "@bad/pkg 3.1.4" "evil 1.0.0" "some 1.5.0"
run npm
check "own and downloaded files read; scoped name with every version; own file first" "evil@1.0.0:own.json @bad/pkg@3.1.4:the Datadog dataset" "$HITS"
check "entries counted over both" 4 "$HG_CAT_N"
hg_cat_note npm
check "the note names both sources and the age" "note: hiveguard compared the checked versions with its list of compromised packages (4 entries for npm in $CAT: 1 own file, the Datadog dataset downloaded today)" "$HG_CAT_NOTE"
hg_cat_extra npm
check "a fresh copy: no extra note" 0 "${#HG_CAT_EXTRA[@]}"
hg_cat_extra rubygems
check "no dataset for rubygems: no extra note" 0 "${#HG_CAT_EXTRA[@]}"
run rubygems; hg_cat_note RubyGems
check "rubygems, no entries: not consulted, never \"compared\" (no false green)" "note: hiveguard's list of compromised packages was not consulted (hiveguard's list has no entries for rubygems)|0" "$HG_CAT_NOTE|$HG_CAT_OK"

# a name asked for without a version ("*" in the tree): only every-version entries hit
tree "@bad/pkg *" "some *" "evil *"
run npm
check "tree version *: only every-version entries" "@bad/pkg@*:the Datadog dataset" "$HITS"
printf 'some\nevil\nfine\n' > "$W/names"
hg_cat_lookup npm "$W/names" "$W"
check "lookup: names with some versions listed" "evil	1.0.0|some	1.0.0, 2.0.0" "$(printf '%s\n' "${HG_CAT_SOME[@]}" | sort | tr '\n' '|' | sed 's/|$//')"
cat_file downloaded/datadog-npm.json "$(entry npm many 1 2 3 4 5 6 7)"
printf 'many\n' > "$W/names"
tree "x 1"; run npm
hg_cat_lookup npm "$W/names" "$W"
check "lookup: at most five versions, then …" "many	1, 2, 3, 4, 5, …" "${HG_CAT_SOME[0]:-}"

# stale, missing, switched off, BB_CATALOG
printf 'fetched=%s\n' "$(( $(date +%s) - 10 * 86400 ))" > "$CAT/downloaded/datadog-npm.state"
hg_cat_extra npm
check "a copy older than 7 days: named" "note: hiveguard's copy of the Datadog dataset for npm was downloaded 10 days ago: run \`hiveguard list update\`" "${HG_CAT_EXTRA[0]:-}"
printf 'compromised_download=off\n' > "$HIVEGUARD_CONFIG"
hg_cat_extra npm
check "… and says downloading is off" "note: hiveguard's copy of the Datadog dataset for npm was downloaded 10 days ago: run \`hiveguard list update\` (downloading is switched off: compromised_download in $HIVEGUARD_CONFIG)" "${HG_CAT_EXTRA[0]:-}"
check "the config switch is read as data" 1 "$(hg_list_download_on; echo $?)"
check "the env switch wins for one run" 0 "$(HIVEGUARD_COMPROMISED_DOWNLOAD=1 hg_list_download_on; echo $?)"
rm -f "$HIVEGUARD_CONFIG"
rm -f "$CAT/downloaded/datadog-npm.state"
hg_cat_extra npm
check "a copy of unknown age: named" "note: hiveguard's copy of the Datadog dataset for npm was downloaded at an unknown time: run \`hiveguard list update\`" "${HG_CAT_EXTRA[0]:-}"
hg_cat_extra pypi
check "pypi not downloaded: named" "note: the Datadog dataset for pypi has not been downloaded yet: run \`hiveguard list update\`" "${HG_CAT_EXTRA[0]:-}"
export BB_CATALOG="$SB/old"
hg_cat_extra rubygems
check "BB_CATALOG set: said once, not read" "note: BB_CATALOG is set but no longer read; hiveguard's list of compromised packages is in $CAT (HIVEGUARD_COMPROMISED moves it)|1" "${HG_CAT_EXTRA[0]:-}|${#HG_CAT_EXTRA[@]}"
unset BB_CATALOG
check "garbled times are unknown, never an error" \
  "at an unknown time|at an unknown time|at an unknown time|-1|today" \
  "$(hg_list_age 08)|$(hg_list_age 0123456789)|$(hg_list_age 123456789012345678901234567890)|$(hg_list_age 09 >/dev/null; echo "$HG_LIST_AGE_DAYS")|$(hg_list_age "$(date +%s)")"
check "age words" "today|1 day ago|3 days ago|at an unknown time" "$(hg_list_age "$(date +%s)")|$(hg_list_age $(( $(date +%s) - 86400 - 5 )))|$(hg_list_age $(( $(date +%s) - 3 * 86400 - 5 )))|$(hg_list_age x)"
CAT="$SB/cat"

# --- the catalogue is data -----------------------------------------------------------
fresh_cat
printf '{"entries":[{"ecosystem":"npm","package":"a\\tb\\nc$(touch %s/pwned)","versions":["1\\n2"]}]}\n' "$SB" > "$CAT/a.json"
tree "a 1"
run npm
check "tabs and line breaks in names flattened; nothing run" "|1" "$HITS|$HG_CAT_N"
check "… nothing was run" no "$([ -e "$SB/pwned" ] && echo yes || echo no)"

# --- requirements → pairs -----------------------------------------------------------
printf '# c\n\nrequests[socks]==2.0 ; python_version > "3"\nidna==3.20\n' > "$W/req"
hg_cat_tree_req "$W/req" "$W/pairs"
check "requirements lines → pairs" "requests	2.0|idna	3.20" "$(tr '\n' '|' < "$W/pairs" | sed 's/|$//')"
unset HIVEGUARD_COMPROMISED

add_done
