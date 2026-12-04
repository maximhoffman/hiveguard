#!/usr/bin/env bash
# tests/add-catalogue.test.sh — bin/add-catalogue.sh: the checked tree against
# the bumblebee guard's catalogue, per ecosystem (design 16.6 c). The
# functions are sourced from the sandbox copy and run on fixture catalogues
# written here; no manager, no scanner, no network.
#
# Usage: bash tests/add-catalogue.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

# shellcheck disable=SC1091
. "$SB/bin/add-catalogue.sh"

CAT="$SB/cat"; W="$SB/work"; mkdir -p "$W"
fresh_cat() { rm -rf "$CAT"; mkdir -p "$CAT"; export BB_CATALOG="$CAT"; }
entry() {  # ecosystem package version… → one entry (JSON)
  local e="$1" p="$2"; shift 2
  jq -cn --arg e "$e" --arg p "$p" '{ecosystem: $e, package: $p, versions: $ARGS.positional}' --args "$@"
}
cat_file() {  # file entry… → $CAT/<file>
  local f="$1"; shift
  jq -n '{schema_version: "0.2.0", entries: $ARGS.positional | map(fromjson)}' --args "$@" > "$CAT/$f"
}
tree() { printf '%s\n' "$@" | tr ' ' '\t' > "$W/tree"; }  # "name version"…
# run <eco> — hits as "pair@file-basename" joined by spaces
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
check "pypi: versions as written (no v folding)" "" "$HITS"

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
check "a broken file: not consulted, named" "0|$CAT/c.json could not be read: not valid JSON, or not in the catalogue's form" "$HG_CAT_OK|$HG_CAT_WHY"
hg_cat_note npm
check "the not-consulted note" "note: the bumblebee guard's catalogue of compromised packages was not consulted ($CAT/c.json could not be read: not valid JSON, or not in the catalogue's form)" "$HG_CAT_NOTE"
rm -f "$CAT/c.json"
run npm; hg_cat_note npm
check "the consulted note (2 entries)" "note: hiveguard compared the checked versions with the bumblebee guard's catalogue of compromised packages (2 entries for npm in $CAT)" "$HG_CAT_NOTE"
export BB_CATALOG="$SB/nope"
run npm
check "no folder: not consulted, no hits" "0||there is no catalogue folder at $SB/nope" "$HG_CAT_OK|$HITS|$HG_CAT_WHY"
fresh_cat
cat_file a.json "$(entry npm evil 1.0.0)"
hg_cat_check npm "" "$W"
check "no tree: not consulted" "0|internal: the checked versions could not be listed" "$HG_CAT_OK|$HG_CAT_WHY"
check "an ecosystem without rules (cargo)" 1 "$(_hg_cat_rules cargo >/dev/null; echo $?)"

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
unset BB_CATALOG

add_done
