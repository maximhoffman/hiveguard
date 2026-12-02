# add-resolve-cargo.sh — the cargo resolver of `hiveguard add` (design D§5.5,
# plan T6, fix wave after the Fable review). Sourced by safe-add; defines
# hg_plan_cargo, hg_resolve_cargo and helpers named _hgr_cargo_*; nothing runs
# at load time. bash 3.2.
#
# Per crate, in $TMP/cargo/<i>/: a manifest whose only dependency is the
# crate, `cargo generate-lockfile` (the fresh tree), then the lockfile the
# crate was published with, read out of its .crate archive without unpacking
# it. Which of the two `cargo install` uses depends on the cargo version and
# on --locked, so both are scanned. The state of the published lockfile is
# critical core C (D§5.5 table, as amended by the orchestrator):
#   archive is the one cargo would install (SHA-256 = the fresh lock's
#   checksum), listed, exactly one entry is byte-exact <n>-<v>/Cargo.lock,
#   extracted non-empty, parses strictly → both lockfiles go to the gate
#   archive as above, no listing entry that normalises to <n>-<v>/cargo.lock
#                                   → the fresh lockfile only
#   anything else                   → could not be checked
# The install is pinned to the checked version of each crate (`name@X`, which
# cargo install reads as exactly X for a full version) and gets --locked when
# every crate's published lockfile was checked; the user's own words stay in
# INSTALL_ARGV_UNCHECKED for --allow-unchecked.
# No project copy (cargo install ignores the project in the current folder),
# no PROJ_*, no cd: cargo gets --manifest-path and runs in the user's folder,
# where `cargo install` will read the same cargo configuration.

# Character sets, spelt out so that no locale can widen a range.
_HGR_CARGO_AN='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
_HGR_CARGO_D='0123456789'
_HGR_CARGO_RE_CRATE="^[${_HGR_CARGO_AN}_-]+\$"
_HGR_CARGO_RE_REQ="^[${_HGR_CARGO_AN}.^~<>=*,+-]+\$"
_HGR_CARGO_RE_FEAT="^[${_HGR_CARGO_AN}_+./-]+\$"
_HGR_CARGO_RE_FEATS="^[${_HGR_CARGO_AN}_+./, -]+\$"
_HGR_CARGO_RE_FULLVER="^[${_HGR_CARGO_D}]+[.][${_HGR_CARGO_D}]+[.][${_HGR_CARGO_D}]+(-[${_HGR_CARGO_AN}.-]+)?([+][${_HGR_CARGO_AN}.-]+)?\$"
_HGR_CARGO_RE_VER="^[${_HGR_CARGO_AN}.+-]+\$"
_HGR_CARGO_RE_SUM="^[0123456789abcdef]{64}\$"
_HGR_CARGO_SRC_GIT='registry+https://github.com/rust-lang/crates.io-index'
_HGR_CARGO_ROOT='hiveguard-resolve'
_HGR_CARGO_US=$'\037'
_HGR_CARGO_UNTRUSTED='the archive holds its lockfile in a form the check does not trust'

# _hgr_cargo_nu <word> — sets the "not understood" reason; returns 1.
_hgr_cargo_nu() {
  UNCHECKED_REASON="'$1' is not understood by the check (cargo)"
  return 1
}

# _hgr_cargo_req <text> — the manifest requirement for what the user typed.
# No blank anywhere. A requirement iff it starts with one of < > = ^ ~ or
# holds a *; otherwise it must be a full version (N.N.N, optional -pre and
# +build), which is exact in cargo install and so becomes =X. Anything else
# is refused. Sets _HGR_CARGO_R; 1 when refused.
_hgr_cargo_req() {
  _HGR_CARGO_R=""
  [[ "$1" =~ $_HGR_CARGO_RE_REQ ]] || return 1
  case "$1" in
    '<'*|'>'*|'='*|'^'*|'~'*|*'*'*) _HGR_CARGO_R="$1"; return 0 ;;
  esac
  [[ "$1" =~ $_HGR_CARGO_RE_FULLVER ]] || return 1
  _HGR_CARGO_R="=$1"
  return 0
}

# _hgr_cargo_feats <value> — appends the features of one --features value
# (comma- or blank-separated) to _HGR_CARGO_FL as TOML strings; 1 when refused.
_hgr_cargo_feats() {
  local rest f n=0
  [[ "$1" =~ $_HGR_CARGO_RE_FEATS ]] || return 1
  rest="${1//,/ }"
  while :; do
    rest="${rest#"${rest%%[! ]*}"}"
    [ -n "$rest" ] || break
    f="${rest%% *}"
    rest="${rest#"$f"}"
    [[ "$f" =~ $_HGR_CARGO_RE_FEAT ]] || return 1
    _HGR_CARGO_FL="${_HGR_CARGO_FL:+$_HGR_CARGO_FL, }\"$f\""
    n=$((n + 1))
  done
  [ "$n" -ge 1 ] || return 1
  return 0
}

hg_plan_cargo() {
  local n="${#USER_ARGS[@]}" i=0 w v name raw have_ver=0 ver_raw="" label="" k vidx=-1
  local -a crates raws reqs widx
  crates=(); raws=(); reqs=(); widx=()
  # The install command exists whatever the check makes of the arguments, so
  # that --allow-unchecked has something to run (plan §2.2). The user's own
  # words stay in INSTALL_ARGV_UNCHECKED; INSTALL_ARGV is pinned after the
  # resolution.
  INSTALL_ARGV=(cargo install "${USER_ARGS[@]}")
  INSTALL_ARGV_UNCHECKED=(cargo install "${USER_ARGS[@]}")
  _HGR_CARGO_CRATES=(); _HGR_CARGO_REQS=(); _HGR_CARGO_TYPED=(); _HGR_CARGO_WIDX=()
  _HGR_CARGO_VIDX=-1; _HGR_CARGO_FL=""; _HGR_CARGO_DEF=true

  # A word that would break a line is refused, never printed (rule 5).
  while [ "$i" -lt "$n" ]; do
    case "${USER_ARGS[$i]}" in
      *[[:cntrl:]]*)
        UNCHECKED_REASON="an argument with a control character is not understood by the check (cargo)"
        return 1 ;;
    esac
    i=$((i + 1))
  done

  i=0
  while [ "$i" -lt "$n" ]; do
    w="${USER_ARGS[$i]}"
    case "$w" in
      --all-features)
        UNCHECKED_REASON="'--all-features' is not covered; name the features with --features"
        return 1 ;;
      --git|--git=*|--path|--path=*|--registry|--registry=*|--index|--index=*)
        UNCHECKED_REASON="'${w%%=*}' installs are not covered (the crate does not come from crates.io)"
        return 1 ;;
      --example|--example=*|--examples)
        UNCHECKED_REASON="'${w%%=*}' builds with the crate's development dependencies, which the check does not resolve; not covered"
        return 1 ;;
      --version|--vers|--features|-F|--bin|--profile|-j|--root)
        k=$((i + 1))
        [ "$k" -lt "$n" ] || { _hgr_cargo_nu "$w"; return 1; }
        v="${USER_ARGS[$k]}"
        case "$v" in ''|-*) _hgr_cargo_nu "$w"; return 1 ;; esac
        case "$w" in
          --version|--vers)
            [ "$have_ver" = 0 ] || { _hgr_cargo_nu "$w"; return 1; }
            _hgr_cargo_req "$v" || { _hgr_cargo_nu "$v"; return 1; }
            have_ver=1; ver_raw="$v"; vidx="$i" ;;
          --features|-F)
            _hgr_cargo_feats "$v" || { _hgr_cargo_nu "$v"; return 1; } ;;
        esac
        i=$((k + 1)); continue ;;
      --no-default-features) _HGR_CARGO_DEF=false ;;
      --locked|--bins|--debug|-q|-v) ;;
      ''|-*) _hgr_cargo_nu "$w"; return 1 ;;
      *)
        name="${w%%@*}"; raw=""
        case "$w" in
          *@*) raw="${w#*@}"
               [ -n "$raw" ] || { _hgr_cargo_nu "$w"; return 1; }
               _hgr_cargo_req "$raw" || { _hgr_cargo_nu "$w"; return 1; } ;;
          *) _HGR_CARGO_R="" ;;
        esac
        [[ "$name" =~ $_HGR_CARGO_RE_CRATE ]] || { _hgr_cargo_nu "$w"; return 1; }
        crates+=("$name"); raws+=("$raw"); reqs+=("$_HGR_CARGO_R"); widx+=("$i") ;;
    esac
    i=$((i + 1))
  done

  if [ "${#crates[@]}" -eq 0 ]; then
    USAGE_MSG="no crate given"
    return 2
  fi
  if [ "$have_ver" = 1 ]; then
    if [ "${#crates[@]}" -ne 1 ]; then
      UNCHECKED_REASON="'--version' with more than one crate is not covered (cargo)"
      return 1
    fi
    if [ -n "${raws[0]}" ]; then
      UNCHECKED_REASON="'--version' together with '${crates[0]}@${raws[0]}' is not understood by the check (cargo)"
      return 1
    fi
    _hgr_cargo_req "$ver_raw" || { _hgr_cargo_nu "$ver_raw"; return 1; }
    raws[0]="$ver_raw"; reqs[0]="$_HGR_CARGO_R"
  fi

  i=0
  while [ "$i" -lt "${#crates[@]}" ]; do
    [ -n "${reqs[$i]}" ] || reqs[$i]='*'
    label="${label:+$label, }${crates[$i]}${raws[$i]:+@${raws[$i]}}"
    [ -n "${raws[$i]}" ] || raws[$i]=latest
    i=$((i + 1))
  done
  _HGR_CARGO_CRATES=("${crates[@]}")
  _HGR_CARGO_REQS=("${reqs[@]}")
  _HGR_CARGO_TYPED=("${raws[@]}")
  _HGR_CARGO_WIDX=("${widx[@]}")
  _HGR_CARGO_VIDX="$vidx"
  PKG_LABEL="$label"
  return 0
}

# _hgr_cargo_scan <lockfile> <crate> <root> <out> — reads a Cargo.lock into
# <out>, one record per line, fields separated by \037:
#   B name version source match checksum
#                     one per [[package]] block (match: 1 when the name
#                     equals <crate>, case and -/_ folded)
#   R name version    an entry of <root>'s dependencies naming <crate>
#   X                 the file is not in the form cargo writes: a table header
#                     other than exactly [[package]], [metadata] or
#                     [[patch.unused]]; a block without name or version; a
#                     line in a block or in a dependencies array that is not
#                     in cargo's form; the file ending inside an array
# Returns awk's status.
_hgr_cargo_scan() {
  awk -v want="$2" -v root="$3" -v us="$_HGR_CARGO_US" '
    function fold(s) { s = tolower(s); gsub(/_/, "-", s); return s }
    function val(s) { sub(/^[a-z]+ = "/, "", s); sub(/"$/, "", s); return s }
    function flush(   j, e, p) {
      if (inb) {
        if (nm == "" || vr == "") bad = 1
        printf "B%s%s%s%s%s%s%s%d%s%s\n", us, nm, us, vr, us, sr, us, (fold(nm) == fw), us, ck
        if (root != "" && nm == root) {
          for (j = 0; j < nd; j++) {
            e = dep[j]; split(e, p, " ")
            if (fold(p[1]) == fw) printf "R%s%s%s%s\n", us, p[1], us, p[2]
          }
        }
      }
      inb = 0; nm = ""; vr = ""; sr = ""; ck = ""; nd = 0; indeps = 0
    }
    BEGIN { fw = fold(want) }
    # Inside a dependencies array: only a quoted string with an optional
    # comma (blanks and tabs around it), closed by a line that is exactly ].
    indeps {
      if ($0 == "]") { indeps = 0; next }
      if ($0 !~ /^[ \t]*"[^"]*",?[ \t]*$/) { bad = 1; next }
      e = $0; gsub(/^[ \t]*"|",?[ \t]*$/, "", e); dep[nd++] = e; next
    }
    /^[[:space:]]*\[/ {
      hdr = $0; flush()
      if (hdr == "[[package]]") inb = 1
      else if (hdr != "[metadata]" && hdr != "[[patch.unused]]") bad = 1
      next
    }
    # Inside a [[package]] block: only the lines cargo writes.
    inb && /^name = "[^"]*"$/ { nm = val($0); next }
    inb && /^version = "[^"]*"$/ { vr = val($0); next }
    inb && /^source = "[^"]*"$/ { sr = val($0); next }
    inb && /^checksum = "[^"]*"$/ { ck = val($0); next }
    inb && $0 == "dependencies = [" { indeps = 1; next }
    inb && $0 == "" { next }
    inb { bad = 1; next }
    END { if (indeps) bad = 1; flush(); if (bad) print "X" }
  ' "$1" > "$4"
}

# _hgr_cargo_crates_io <source> — 0 when the source is the crates.io index.
# Only the one form: cargo writes crates.io under this name in Cargo.lock
# whatever protocol fetched the index (a sparse+ source in a lock is not
# crates.io as cargo writes it, and is refused).
_hgr_cargo_crates_io() {
  [ "$1" = "$_HGR_CARGO_SRC_GIT" ] && return 0
  return 1
}

# _hgr_cargo_fresh <i> — the fresh resolution of crate <i>. Sets
# _HGR_CARGO_LOCK, _HGR_CARGO_MIN, _HGR_CARGO_NAME, _HGR_CARGO_VER,
# _HGR_CARGO_SUM; 1 with UNCHECKED_REASON.
_hgr_cargo_fresh() {
  local i="$1" crate="${_HGR_CARGO_CRATES[$1]}" req="${_HGR_CARGO_REQS[$1]}"
  local dir="$TMP/cargo/$(($1 + 1))" rc msg t a b c m s nb=0 nm=0 bad=0 nroot=0
  local mname="" mver="" msrc="" msum="" rv="" nr=0 offn="" offs="" have_off=0
  local -a bn bv bs bk
  bn=(); bv=(); bs=(); bk=()
  mkdir "$dir" "$dir/src" \
    || { UNCHECKED_REASON="internal: the cargo work folder could not be made"; return 1; }
  printf '[package]\nname = "%s"\nversion = "0.0.0"\nedition = "2021"\npublish = false\n\n[workspace]\n\n[dependencies]\n%s = { version = "%s", default-features = %s, features = [%s] }\n' \
      "$_HGR_CARGO_ROOT" "$crate" "$req" "$_HGR_CARGO_DEF" "$_HGR_CARGO_FL" > "$dir/Cargo.toml" \
    && : > "$dir/src/lib.rs" \
    || { UNCHECKED_REASON="internal: the cargo manifest could not be written"; return 1; }

  # cargo install does not honour rust-version when it picks a version; the
  # resolution is told the same (passed with env, never exported).
  rc=0
  run_bounded "$HG_TIMEOUT" "$dir/cargo.out" "$dir/cargo.err" \
    env CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow \
    cargo generate-lockfile --manifest-path "$dir/Cargo.toml" || rc=$?
  if [ "$rc" != 0 ]; then
    msg="$(hg_first_line "$dir/cargo.err" '^error' '^[[:space:]]*(Updating|Locking|Adding|Downloading|Downloaded|Blocking|warning|note|help)')" || msg=""
    hg_resolve_failed cargo "$rc" "$msg"; return 1
  fi
  _HGR_CARGO_LOCK="$dir/Cargo.lock"
  if [ ! -f "$_HGR_CARGO_LOCK" ] || [ -L "$_HGR_CARGO_LOCK" ] || [ ! -s "$_HGR_CARGO_LOCK" ]; then
    hg_resolve_failed cargo 0 "it wrote no Cargo.lock"; return 1
  fi
  _hgr_cargo_scan "$_HGR_CARGO_LOCK" "$crate" "$_HGR_CARGO_ROOT" "$dir/fresh.rec" \
    && [ -r "$dir/fresh.rec" ] \
    || { hg_resolve_failed cargo 0 "the Cargo.lock it wrote could not be read"; return 1; }
  while IFS="$_HGR_CARGO_US" read -r t a b c m s; do
    case "$t" in
      X) bad=1 ;;
      B) nb=$((nb + 1))
         if [ "$a" = "$_HGR_CARGO_ROOT" ] && [ -z "$c" ]; then
           nroot=$((nroot + 1))
         elif ! _hgr_cargo_crates_io "$c"; then
           # Every package of the tree but the root comes from crates.io.
           if [ "$have_off" = 0 ]; then have_off=1; offn="$a"; offs="$c"; fi
         fi
         if [ "$m" = 1 ] && [ -n "$c" ]; then
           nm=$((nm + 1)); bn+=("$a"); bv+=("$b"); bs+=("$c"); bk+=("$s")
         fi ;;
      R) nr=$((nr + 1)); rv="$b" ;;
    esac
  done < "$dir/fresh.rec"
  if [ "$bad" = 1 ]; then
    hg_resolve_failed cargo 0 "the Cargo.lock it wrote could not be parsed"; return 1
  fi
  if [ "$have_off" = 1 ]; then
    [ -n "$offs" ] || offs="a local path"
    UNCHECKED_REASON="'$(_hg_clean_line "$offn")' in the resolved tree does not come from crates.io ($(_hg_clean_line "$offs")); not covered"
    return 1
  fi
  if [ "$nroot" -ne 1 ] || [ "$nr" -ne 1 ] || [ "$nm" -eq 0 ]; then
    hg_resolve_failed cargo 0 "'$crate' is not in the Cargo.lock it wrote"; return 1
  fi
  # The root names one entry for the crate; with one registry block of that
  # name it is that block, with several the entry's version picks it.
  if [ "$nm" -eq 1 ]; then
    mname="${bn[0]}"; mver="${bv[0]}"; msrc="${bs[0]}"; msum="${bk[0]}"
    if [ -n "$rv" ] && [ "$rv" != "$mver" ]; then
      hg_resolve_failed cargo 0 "'$crate' is not in the Cargo.lock it wrote"; return 1
    fi
  else
    [ -n "$rv" ] || { hg_resolve_failed cargo 0 "the Cargo.lock it wrote does not say which '$crate' was resolved"; return 1; }
    a=0; b=0
    while [ "$a" -lt "$nm" ]; do
      if [ "${bv[$a]}" = "$rv" ]; then
        b=$((b + 1)); mname="${bn[$a]}"; mver="${bv[$a]}"; msrc="${bs[$a]}"; msum="${bk[$a]}"
      fi
      a=$((a + 1))
    done
    [ "$b" -eq 1 ] || { hg_resolve_failed cargo 0 "the Cargo.lock it wrote does not say which '$crate' was resolved"; return 1; }
  fi
  _hgr_cargo_crates_io "$msrc" || { hg_resolve_failed cargo 0 "'$crate' is not in the Cargo.lock it wrote"; return 1; }
  if ! [[ "$mname" =~ $_HGR_CARGO_RE_CRATE ]] || ! [[ "$mver" =~ $_HGR_CARGO_RE_VER ]]; then
    hg_resolve_failed cargo 0 "'$crate' is not in the Cargo.lock it wrote"; return 1
  fi
  # The floor: every block the scanner lists, the skipped root left out —
  # source-less blocks included (the scanner lists them; fixture
  # osv-cargo-time.json lists the root). At least the crate itself.
  _HGR_CARGO_MIN=$((nb - nroot))
  [ "$_HGR_CARGO_MIN" -ge 1 ] || { hg_resolve_failed cargo 0 "'$crate' is not in the Cargo.lock it wrote"; return 1; }
  _HGR_CARGO_NAME="$mname"; _HGR_CARGO_VER="$mver"; _HGR_CARGO_SUM="$msum"
  return 0
}

# _hgr_cargo_pubfail <crate> <why> — the "anything else" row; returns 1.
_hgr_cargo_pubfail() {
  UNCHECKED_REASON="the lockfile '$1' was published with could not be read: $2"
  return 1
}

# _hgr_cargo_why <rc> <stderr-file> <ere> <what> — the tool's message for a
# failed call, or the time limit.
_hgr_cargo_why() {
  local w
  if [ "$1" = 124 ]; then
    printf '%s took longer than %ss\n' "$4" "$HG_TIMEOUT"; return 0
  fi
  w="$(hg_first_line "$2" "$3")" || w=""
  [ -n "$w" ] || w="exit $1"
  printf '%s\n' "$w"
  return 0
}

# _hgr_cargo_published <i> — the published lockfile of crate <i> at the
# version the fresh lockfile holds (never the user's text). Sets
# _HGR_CARGO_PLOCK (empty: row 2, the fresh tree is the only one) and
# _HGR_CARGO_PMIN; 1 with UNCHECKED_REASON. Rows 1 and 2 are reached only
# through statuses tested here, in the table's order; everything else is
# row 3.
_hgr_cargo_published() {
  local crate="${_HGR_CARGO_CRATES[$1]}" dir="$TMP/cargo/$(($1 + 1))"
  local name="$_HGR_CARGO_NAME" ver="$_HGR_CARGO_VER" arc rc why grc member pub sum
  local t a b c m s nb=0 self=0 bad=0 hit exact na first offn="" have_off=0
  _HGR_CARGO_PLOCK=""; _HGR_CARGO_PMIN=0
  member="$name-$ver/Cargo.lock"
  mkdir "$dir/download" \
    || { UNCHECKED_REASON="internal: the cargo work folder could not be made"; return 1; }
  arc="$dir/download/$name-$ver.crate"

  # Download; + in a version is %2B in the URL.
  rc=0
  run_bounded "$HG_TIMEOUT" "$dir/curl.out" "$dir/curl.err" \
    curl -q -fsSL --proto =https -o "$arc" "https://static.crates.io/crates/$name/$name-${ver//+/%2B}.crate" || rc=$?
  if [ "$rc" != 0 ]; then
    why="$(_hgr_cargo_why "$rc" "$dir/curl.err" '^curl:' 'the download')" || why="exit $rc"
    _hgr_cargo_pubfail "$crate" "$why"; return 1
  fi
  if [ ! -f "$arc" ] || [ -L "$arc" ] || [ ! -s "$arc" ]; then
    _hgr_cargo_pubfail "$crate" "the download was empty"; return 1
  fi

  # The archive must be the one cargo would install: its SHA-256 is the
  # checksum the fresh lockfile holds for the crate.
  rc=0
  run_bounded "$HG_TIMEOUT" "$dir/sum.out" "$dir/sum.err" shasum -a 256 "$arc" || rc=$?
  if [ "$rc" != 0 ]; then
    why="$(_hgr_cargo_why "$rc" "$dir/sum.err" '.' 'computing the archive checksum')" || why="exit $rc"
    _hgr_cargo_pubfail "$crate" "the archive checksum could not be computed: $why"; return 1
  fi
  sum="$(sed -n '1s/^\([0123456789abcdef]\{64\}\) .*/\1/p' "$dir/sum.out")" || sum=""
  if ! [[ "$sum" =~ $_HGR_CARGO_RE_SUM ]]; then
    _hgr_cargo_pubfail "$crate" "the archive checksum could not be computed"; return 1
  fi
  if ! [[ "$_HGR_CARGO_SUM" =~ $_HGR_CARGO_RE_SUM ]] || [ "$sum" != "$_HGR_CARGO_SUM" ]; then
    _hgr_cargo_pubfail "$crate" "the downloaded archive is not the one cargo would install"; return 1
  fi

  # Listing.
  rc=0
  run_bounded "$HG_TIMEOUT" "$dir/list.out" "$dir/list.err" tar -tzf "$arc" || rc=$?
  if [ "$rc" != 0 ]; then
    why="$(_hgr_cargo_why "$rc" "$dir/list.err" '^tar:' 'listing the archive')" || why="exit $rc"
    _hgr_cargo_pubfail "$crate" "$why"; return 1
  fi
  grc=0; grep -q -v -E '^[[:space:]]*$' "$dir/list.out" || grc=$?
  case "$grc" in
    0) ;;
    1) _hgr_cargo_pubfail "$crate" "the archive listing was empty"; return 1 ;;
    *) _hgr_cargo_pubfail "$crate" "the archive listing could not be read"; return 1 ;;
  esac
  # A listing of this crate holds its manifest; one that does not is not
  # trusted to say "no lockfile".
  grc=0; grep -q -x -F -e "$name-$ver/Cargo.toml" "$dir/list.out" || grc=$?
  case "$grc" in
    0) ;;
    1) _hgr_cargo_pubfail "$crate" "the archive does not hold $name-$ver/Cargo.toml"; return 1 ;;
    *) _hgr_cargo_pubfail "$crate" "the archive listing could not be read"; return 1 ;;
  esac
  # The member: every listing line normalised (lower case; leading ./, /./
  # and // collapsed) and compared with the normalised member. No match is
  # row 2; exactly one match that is byte-exact is row 1; anything else (a
  # case variant, a doubled slash, the member twice) is row 3. Before that,
  # a name in the crate's top folder with a byte outside printable ASCII is
  # row 3 too: a case-insensitive volume may fold it to Cargo.lock.
  awk -v want="$member" -v top="$name-$ver" -v us="$_HGR_CARGO_US" '
    function plain(s,   i) {
      for (i = 1; i <= length(s); i++) if (index(asc, substr(s, i, 1)) == 0) return 0
      return 1
    }
    function norm(s) {
      s = tolower(s)
      while (sub(/^\.\//, "", s)) ;
      while (gsub(/\/\.\//, "/", s)) ;
      while (gsub(/\/\/+/, "/", s)) ;
      return s
    }
    BEGIN {
      asc = ""; for (c = 32; c <= 126; c++) asc = asc sprintf("%c", c)
      w = norm(want); t = tolower(top) "/"; n = 0; ex = 0; na = 0; first = ""
    }
    {
      v = norm($0)
      if (v == w) { n++; if (n == 1) first = $0; if ($0 == want) ex++ }
      if (substr(v, 1, length(t)) == t) {
        r = substr(v, length(t) + 1); sub(/\/$/, "", r)
        if (index(r, "/") == 0 && !plain($0)) na++
      }
    }
    END { printf "%d%s%d%s%d%s%s\n", n, us, ex, us, na, us, first }
  ' "$dir/list.out" > "$dir/member.rec" \
    || { _hgr_cargo_pubfail "$crate" "the archive listing could not be read"; return 1; }
  hit=""; exact=""; na=""; first=""
  IFS="$_HGR_CARGO_US" read -r hit exact na first < "$dir/member.rec" \
    || { _hgr_cargo_pubfail "$crate" "the archive listing could not be read"; return 1; }
  case "$hit$exact$na" in
    ''|*[!0123456789]*) _hgr_cargo_pubfail "$crate" "the archive listing could not be read"; return 1 ;;
  esac
  if [ "$na" != 0 ]; then
    _hgr_cargo_pubfail "$crate" "the archive holds a file name the check does not trust"; return 1
  fi
  if [ "$hit" = 0 ]; then
    return 0                            # row 2: listed, no such member
  elif [ "$hit" = 1 ] && [ "$exact" = 1 ]; then
    :                                   # row 1, if the extraction holds
  elif [ "$hit" -gt 1 ]; then
    _hgr_cargo_pubfail "$crate" "$_HGR_CARGO_UNTRUSTED (listed $hit times)"; return 1
  else
    _hgr_cargo_pubfail "$crate" "$_HGR_CARGO_UNTRUSTED (listed as '$(_hg_clean_line "$first")')"; return 1
  fi

  # Extraction of the one member, printed to run_bounded's stdout file.
  mkdir "$dir/published" \
    || { UNCHECKED_REASON="internal: the cargo work folder could not be made"; return 1; }
  pub="$dir/published/Cargo.lock"
  rc=0
  run_bounded "$HG_TIMEOUT" "$pub" "$dir/extract.err" tar -xzOf "$arc" "$member" || rc=$?
  if [ "$rc" != 0 ]; then
    why="$(_hgr_cargo_why "$rc" "$dir/extract.err" '^tar:' 'reading the lockfile from the archive')" || why="exit $rc"
    _hgr_cargo_pubfail "$crate" "$why"; return 1
  fi
  if [ ! -f "$pub" ] || [ -L "$pub" ] || [ ! -s "$pub" ]; then
    _hgr_cargo_pubfail "$crate" "the extracted lockfile was empty"; return 1
  fi
  _hgr_cargo_scan "$pub" "$name" "" "$dir/published.rec" \
    && [ -r "$dir/published.rec" ] \
    || { _hgr_cargo_pubfail "$crate" "it could not be parsed"; return 1; }
  while IFS="$_HGR_CARGO_US" read -r t a b c m s; do
    case "$t" in
      X) bad=1 ;;
      B) nb=$((nb + 1))
         if [ "$a" = "$name" ] && [ "$b" = "$ver" ]; then
           # The crate itself is exempt once, and only from crates.io or with
           # no source; its name and version twice is not cargo's form.
           if [ "$self" = 1 ]; then
             bad=1
           elif [ -n "$c" ] && ! _hgr_cargo_crates_io "$c"; then
             self=1
             if [ "$have_off" = 0 ]; then have_off=1; offn="$a"; fi
           else
             self=1
           fi
         elif ! _hgr_cargo_crates_io "$c"; then
           # Every package but the crate itself comes from crates.io.
           if [ "$have_off" = 0 ]; then have_off=1; offn="$a"; fi
         fi ;;
    esac
  done < "$dir/published.rec"
  if [ "$bad" = 1 ]; then
    _hgr_cargo_pubfail "$crate" "it could not be parsed"; return 1
  fi
  if [ "$nb" -eq 0 ] || [ "$self" != 1 ]; then
    _hgr_cargo_pubfail "$crate" "it does not list $name $ver"; return 1
  fi
  if [ "$have_off" = 1 ]; then
    _hgr_cargo_pubfail "$crate" "it holds a package that does not come from crates.io ($(_hg_clean_line "$offn"))"; return 1
  fi
  # Row 1. The floor is every block, the crate itself included (the scanner
  # lists source-less blocks too); a lockfile of the crate alone has floor 1
  # and is handed over like any other.
  _HGR_CARGO_PLOCK="$pub"; _HGR_CARGO_PMIN="$nb"
  return 0
}

# _hgr_cargo_conf_file <file> — prints S when the file sets a default
# registry or replaces crates.io, U when a line that may concern the registry
# or a source is in a form this reader does not follow; nothing otherwise.
# Simple TOML lines only: [table] headers, key = value on one line (dotted and
# quoted keys folded), one-line inline tables. Unrelated settings ([build],
# [net], multi-line arrays outside the registry and source tables) pass.
_hgr_cargo_conf_file() {
  awk -v sq="'" '
    function norm(s) { gsub(/[ \t"]/, "", s); gsub(sq, "", s); return s }
    function hit(k, v) {
      if (k == "registry.default" || k == "source.crates-io.replace-with") return 1
      if (k == "registry" && v ~ /default/) return 1
      if ((k == "source" || k == "source.crates-io") && v ~ /replace-with/ && (k != "source" || v ~ /crates-io/)) return 1
      return 0
    }
    {
      l = $0; sub(/\r$/, "", l)
      if (index(l, "\"") == 0 && index(l, sq) == 0) sub(/#.*/, "", l)
      else if (l ~ /^[ \t]*#/) next
      sub(/^[ \t]+/, "", l); sub(/[ \t]+$/, "", l)
      if (l == "") next
      if (l ~ /^\[\[?[^][]+\]\]?$/) {
        t = l; gsub(/^\[\[?|\]\]?$/, "", t); tbl = norm(t)
        if (tbl ~ /^registry\./) u = 1
        next
      }
      k = l; sub(/=.*/, "", k); kk = k; gsub(sq, "", kk)
      if (index(l, "=") > 1 && kk ~ /^[A-Za-z0-9_." -]+$/) {
        k = norm(k); v = l; sub(/^[^=]*=/, "", v)
        if (tbl != "") k = tbl "." k
        if (hit(k, v)) { s = 1; next }
        if (k ~ /^(registry|source)($|\.)/ && v ~ /^[ \t]*\{/ && v !~ /\}[ \t]*$/) u = 1
        next
      }
      if (tbl ~ /^(registry|source)($|\.)/ || l ~ /registry|source|replace-with/) u = 1
    }
    END { if (s) print "S"; else if (u) print "U" }
  ' "$1"
}

# _hgr_cargo_conf — the cargo configuration `cargo install` reads for its
# registry: CARGO_HOME (or ~/.cargo) and the .cargo folders from the current
# folder upward, config.toml and the legacy config. A default registry or a
# replaced crates.io would make the install fetch from elsewhere than the
# check → 1 with UNCHECKED_REASON. Runs before any cargo call.
_hgr_cargo_conf() {
  local d="$PWD" f r
  local -a files
  files=("${CARGO_HOME:-$HOME/.cargo}/config.toml" "${CARGO_HOME:-$HOME/.cargo}/config")
  while :; do
    files+=("${d%/}/.cargo/config.toml" "${d%/}/.cargo/config")
    [ -z "$d" ] || [ "$d" = / ] && break
    d="${d%/*}"; [ -n "$d" ] || d=/
  done
  for f in "${files[@]}"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    if [ ! -f "$f" ] || [ ! -r "$f" ]; then
      UNCHECKED_REASON="$f could not be read, and cargo reads its registry settings from it; not covered"; UNCHECKED_HINT=""
      return 1
    fi
    r="$(_hgr_cargo_conf_file "$f")" \
      || { UNCHECKED_REASON="$f could not be read, and cargo reads its registry settings from it; not covered"; UNCHECKED_HINT=""; return 1; }
    case "$r" in
      S) UNCHECKED_REASON="$f sets another default registry (or replaces crates.io); the check would look at crates.io while the install uses the other; not covered"
         UNCHECKED_HINT=""; return 1 ;;
      U) UNCHECKED_REASON="$f could not be read, and cargo reads its registry settings from it; not covered"
         UNCHECKED_HINT=""; return 1 ;;
    esac
  done
  return 0
}

hg_resolve_cargo() {
  local n="${#_HGR_CARGO_CRATES[@]}" i=0 j=0 f=0 p=0 nw="${#USER_ARGS[@]}" nopub="" typed w
  local -a locks mins bases rnames rvers argv notes
  locks=(); mins=(); bases=(); rnames=(); rvers=(); notes=()
  if [ -n "${CARGO_REGISTRY_DEFAULT+set}" ]; then
    UNCHECKED_REASON="CARGO_REGISTRY_DEFAULT is set; the install would use another registry than the check; not covered"
    UNCHECKED_HINT="unset CARGO_REGISTRY_DEFAULT, then repeat"
    return 1
  fi
  _hgr_cargo_conf || return 1
  hg_need cargo || return 1
  hg_need curl || return 1
  hg_need tar || return 1
  hg_need shasum || return 1
  [ "$n" -ge 1 ] || { UNCHECKED_REASON="internal: the cargo plan named no crate"; return 1; }
  mkdir "$TMP/cargo" \
    || { UNCHECKED_REASON="internal: the cargo work folder could not be made"; return 1; }
  while [ "$i" -lt "$n" ]; do
    _hgr_cargo_fresh "$i" || return 1
    locks+=("$_HGR_CARGO_LOCK"); mins+=("$_HGR_CARGO_MIN"); bases+=("")
    f=$((f + _HGR_CARGO_MIN))
    rnames+=("$_HGR_CARGO_NAME"); rvers+=("$_HGR_CARGO_VER")
    notes+=("checked ${_HGR_CARGO_CRATES[$i]} ${_HGR_CARGO_TYPED[$i]} = $_HGR_CARGO_VER; installing exactly that")
    _hgr_cargo_published "$i" || return 1
    if [ -n "$_HGR_CARGO_PLOCK" ]; then
      locks+=("$_HGR_CARGO_PLOCK"); mins+=("$_HGR_CARGO_PMIN"); bases+=("")
      p=$((p + _HGR_CARGO_PMIN))
    else
      nopub="${nopub:+$nopub, }${_HGR_CARGO_CRATES[$i]}"
    fi
    i=$((i + 1))
  done

  # The install, pinned: each crate word becomes name@X (cargo install reads
  # a full version without an operator as exactly that version), a --version
  # pair is dropped; every other word stays as typed.
  argv=(cargo install)
  i=0
  while [ "$i" -lt "$nw" ]; do
    if [ "$i" = "$_HGR_CARGO_VIDX" ]; then
      i=$((i + 2)); continue
    fi
    if [ "$j" -lt "$n" ] && [ "$i" = "${_HGR_CARGO_WIDX[$j]}" ]; then
      argv+=("${rnames[$j]}@${rvers[$j]}"); j=$((j + 1))
    else
      argv+=("${USER_ARGS[$i]}")
    fi
    i=$((i + 1))
  done
  [ "$j" -eq "$n" ] || { UNCHECKED_REASON="internal: the cargo install command could not be pinned"; return 1; }

  # An unlocked install resolves again inside the crate's manifest (it may
  # pick older versions for an MSRV-aware crate, or a release made since the
  # check). With every crate's published lockfile checked, --locked makes the
  # install build exactly that tree; --locked covers the whole command, so a
  # single crate without one leaves it off and the note says so.
  if [ -z "$nopub" ]; then
    typed=0
    for w in ${USER_ARGS[@]+"${USER_ARGS[@]}"}; do
      [ "$w" = --locked ] && typed=1
    done
    [ "$typed" = 1 ] || argv+=(--locked)
    i=0
    while [ "$i" -lt "$n" ]; do
      notes+=("installing with --locked: exactly the dependency versions published with ${rnames[$i]} ${rvers[$i]}, which were checked")
      i=$((i + 1))
    done
  elif [ "$n" -eq 1 ]; then
    notes+=("cargo resolves dependencies again at install; a release published since the check, or an older version cargo prefers for this crate, would not have been checked")
  else
    notes+=("$nopub published no lockfile, so the install runs without --locked: cargo resolves dependencies again at install; a release published since the check, or an older version cargo prefers for these crates, would not have been checked")
  fi

  INSTALL_ARGV=("${argv[@]}")
  TREE_NOTES=("${notes[@]}")
  TREE_LOCKS=("${locks[@]}")
  TREE_MIN=("${mins[@]}")
  TREE_BASE=("${bases[@]}")
  TREE_BASE_SUM=("${bases[@]}")
  TREE_NAMES=("${_HGR_CARGO_CRATES[@]}")
  TREE_SKIP=("$_HGR_CARGO_ROOT")
  TREE_FOLD=cargo
  if [ -z "$nopub" ]; then
    TREE_WHERE="checked per crate: a fresh resolution and the lockfile the crate was published with; the install uses the published lockfile (--locked)"
  else
    TREE_WHERE="checked per crate: a fresh resolution, and the lockfile the crate was published with where there is one; the install runs without --locked and resolves again, as the fresh resolution did"
  fi
  # The count line with the resolver's own two numbers (plan T6 (4)): the
  # lockfiles' own counts, which the gate has confirmed as floors; no {N}.
  TREE_COUNT_FMT="tree checked: $f packages freshly resolved + $p from published lockfiles (cargo)"
  return 0
}
