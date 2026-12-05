# add-resolve-composer.sh — the Composer resolver of `hiveguard add` (design
# D§5.7, D§4.1; plan §2.2, §2.5, task T8).
#
# Sourced by bin/safe-add. Defines functions and its own constants only;
# prints nothing; bash 3.2; every command's status is checked (plan §2.2
# rule 1 — errexit does not reach a resolver).
#
# The tree is resolved by Composer itself, in a throwaway copy of the
# project's composer.json and composer.lock made by the project helper (or in
# an empty folder outside a project), with an empty Composer home, scripts and
# plugins off, metadata only:
#   env -u COMPOSER COMPOSER_HOME=… COMPOSER_CACHE_DIR=… \
#     [PATH=$TMP/composer/nosvn:$PATH] \
#     composer require --no-install --no-scripts --no-plugins --no-interaction <args>
# Nothing is exported; the switches reach the one call only.

_HGR_COMPOSER_FLAGS=" --dev -w --update-with-dependencies -W --update-with-all-dependencies --prefer-stable --prefer-lowest --ignore-platform-reqs --sort-packages "
# A spec: vendor/name, optionally followed by :, = or @ and a constraint.
_HGR_COMPOSER_SPEC_ERE='^[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*([:=@].+)?$'
# Composer's own package-name rule, applied to the lower-cased name.
_HGR_COMPOSER_NAME_ERE='^[a-z0-9]([_.-]?[a-z0-9]+)*/[a-z0-9](([_.]|-{1,2})?[a-z0-9]+)*$'
_HGR_COMPOSER_CONS_ERE='^[A-Za-z0-9.*^~<>=!|,@ _+-]+$'
_HGR_COMPOSER_PREQ_ERE='^[A-Za-z0-9*_.-]+$'
# A development branch in a lower-cased "<separator><constraint>": dev-*,
# *-dev (also *.x-dev), the @dev stability flag (F3).
_HGR_COMPOSER_DEV_ERE='(^|[ ,|:=@^~<>!])dev-|-dev($|[ ,|@])|@dev($|[ ,|])'
# Plugins that only place or register files (F1). The check runs without
# plugins; a project allowing any other plugin is not covered. Additions need
# evidence that the plugin cannot change what is resolved. symfony/flex is
# inert only without a Symfony pin (with extra.symfony.require the check
# applies the pin itself, _hgr_composer_flexpin, or stops);
# bamarni/composer-bin-plugin only without extra.bamarni-bin (with it, the
# plugin can forward the command to other folders).
_HGR_COMPOSER_INERT=" composer/installers phpstan/extension-installer dealerdirect/phpcodesniffer-composer-installer composer/package-versions-deprecated ergebnis/composer-normalize bamarni/composer-bin-plugin pestphp/pest-plugin infection/extension-installer symfony/runtime symfony/flex "
# Hosts that Packagist's dist URLs point to (F2): a locked archive from any
# other host must come from a composer-type repository the project declares.
# Additions need evidence (a real Packagist lockfile).
_HGR_COMPOSER_DIST_HOSTS=" api.github.com gitlab.com api.bitbucket.org bitbucket.org "
# config keys of a global config.json known not to change what is resolved (D§5.7).
_HGR_COMPOSER_HARMLESS=" process-timeout cache-dir cache-files-dir cache-repo-dir cache-vcs-dir cache-ttl cache-files-ttl cache-files-maxsize htaccess-protect discard-changes notify-on-install sort-packages optimize-autoloader bin-dir github-oauth gitlab-oauth gitlab-token http-basic bearer "
_HGR_COMPOSER_NOTE_AGAIN="composer resolves again at install; a release published since the check would not have been checked"
_HGR_COMPOSER_RUNS="the install runs this project's scripts and allowed plugins, which the check ran without"
_HGR_COMPOSER_SVN_HINT="the check hid svn from Composer so that it would not write into ~/.subversion; run svn once yourself, then repeat"
_HGR_COMPOSER_AP_OLD="is allowed in this project; the check runs without plugins and cannot tell whether it changes what is installed"
_HGR_COMPOSER_AP_ABSENT="allowed by the project but not installed and not part of this install"
# Trusted plugins (D§16.3, variant 2, second half): safe-add reads the user's
# own hiveguard settings before this file is loaded and hands over
# _HG_TRUST_LIST (" vendor/name … ", lower case) and _HG_TRUST_CFG (the path as
# shown). A trusted plugin found installed or arriving does not stop: the check
# goes on (still without plugins) and warns; the comparison after the install
# reports and scans what the plugin added.
_HGR_COMPOSER_CFG='~/.hiveguard/config'
_HGR_COMPOSER_TRUST_WARN="is allowed by this project and trusted in your hiveguard settings"
_HGR_COMPOSER_TRUST_RUNS="it runs at install and may add packages the check did not see; the installed tree is compared with the checked one afterwards"
_HGR_COMPOSER_TRUST_DISC="  php-http/discovery adds HTTP client and PSR-17 factory packages at install when the project requires none; to make the result predictable, require them yourself (such as symfony/http-client and nyholm/psr7)"
# The Symfony Flex pin (D§16.3 (b); probe of 2026-12-04 with Composer 2.11.3
# and Flex 2.12.0). Flex reads its versions index from these two files (its
# default endpoints, merged in this order, the first one winning per key).
_HGR_COMPOSER_FLEX_URLS="https://raw.githubusercontent.com/symfony/recipes/flex/main/index.json https://raw.githubusercontent.com/symfony/recipes-contrib/flex/main/index.json"
_HGR_COMPOSER_FLEX_NORUN="this project pins Symfony versions through the Flex plugin (extra.symfony.require), but the check cannot tell that Flex runs at install (it must be allowed in allow-plugins and locked in composer.lock); not covered"
# The packages Flex restricts: the splits of its index whose lines include
# the pin's X.Y and at least one other line (Flex drops the rest from its
# list). Input: the two index files as $main and $contrib, the pin's line as
# $line. Lines must be "X.Y"; anything else is not understood.
_HGR_COMPOSER_FLEX_SET='
  def clean: tostring | gsub("[[:cntrl:]]"; "?");
  def flexset:
    ($main[0] | if type == "object" then .versions else error("the index is not a JSON object") end
     | if type == "object" then . else error("the index has no versions") end) as $mv
    | ($contrib[0] | if type == "object" then (.versions // {}) else error("the contrib index is not a JSON object") end
       | if type == "object" then . elif . == [] then {} else error("the contrib index has odd versions") end) as $cv
    | (($cv + $mv).splits | if type == "object" then . else error("the index has no splits") end)
    | [ to_entries[]
        | if (.value | type) == "array" and all(.value[]; type == "string" and test("^[0-9]+\\.[0-9]+$")) then .
          else error("the index lists \(.key | clean) with versions the check does not understand") end
        | select(any(.value[]; . == $line) and any(.value[]; . != $line))
        | .key ];
'

# The one place the manager is started in a folder (plan §2.2 rule 2): runs
# in run_bounded's background child, never in hiveguard's shell.
_hgr_composer_in() { cd "$1" || return 97; shift; exec "$@"; }

# _hgr_composer_match <ere> <text> — 0 match, 1 no match, 2 grep failed.
# LC_ALL=C on the grep command only: the ranges mean ASCII.
_hgr_composer_match() {
  local rc=0
  printf '%s\n' "$2" | LC_ALL=C grep -E -q -e "$1" || rc=$?
  [ "$rc" -eq 0 ] && return 0
  [ "$rc" -eq 1 ] && return 1
  return 2
}

_hgr_composer_nu() { UNCHECKED_REASON="'$1' is not understood by the check (composer)"; UNCHECKED_HINT=""; return 1; }

# _hgr_composer_spec <word> — sets _HGR_COMPOSER_NAME (lower case) or the reason.
_hgr_composer_spec() {
  local a="$1" name cons rc
  _HGR_COMPOSER_NAME=""
  case "$a" in
    *://*|/*|./*|../*|~*|*.zip|*.phar|*.tar|*.tar.gz|*.tgz|git@*)
      UNCHECKED_REASON="'$a' is not a registry package (git, URL, file and alias installs are not covered)"
      return 1 ;;
  esac
  _hgr_composer_match "$_HGR_COMPOSER_SPEC_ERE" "$a"; rc=$?
  [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
  [ "$rc" -eq 0 ] || { _hgr_composer_nu "$a"; return 1; }
  name="${a%%[:=@]*}"
  if [ "$name" != "$a" ]; then
    # A branch, an inline alias or a commit pin (F3): the scanner matches
    # released versions only. Checked on the separator plus the constraint,
    # lower-cased, so that `name@dev` is caught as the stability flag it is.
    cons="$(printf '%s' "${a#"$name"}" | LC_ALL=C tr 'A-Z' 'a-z')" || {
      UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
    rc=1
    case "$cons" in *'#'*|*' as '*) rc=0 ;; esac
    if [ "$rc" -ne 0 ]; then
      _hgr_composer_match "$_HGR_COMPOSER_DEV_ERE" "$cons"; rc=$?
      [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
    fi
    if [ "$rc" -eq 0 ]; then
      UNCHECKED_REASON="'$a' asks for a development branch; the scanner cannot match a branch to advisories; not covered"
      return 1
    fi
    cons="${a#"$name"?}"
    _hgr_composer_match "$_HGR_COMPOSER_CONS_ERE" "$cons"; rc=$?
    [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
    [ "$rc" -eq 0 ] || { _hgr_composer_nu "$a"; return 1; }
  fi
  name="$(printf '%s' "$name" | LC_ALL=C tr 'A-Z' 'a-z')" && [ -n "$name" ] || {
    UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
  _hgr_composer_match "$_HGR_COMPOSER_NAME_ERE" "$name"; rc=$?
  [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
  [ "$rc" -eq 0 ] || { _hgr_composer_nu "$a"; return 1; }
  _HGR_COMPOSER_NAME="$name"
  return 0
}

# ---------------------------------------------------------------------------
# hg_plan_composer — the allowlist of D§5.7. Pure: no manager call.
# ---------------------------------------------------------------------------
hg_plan_composer() {
  local n i a label="" v rc
  # The install: the user's own words, in one assignment (plan §2.2 rule 4).
  INSTALL_ARGV=(composer require "${USER_ARGS[@]}")
  _HGR_COMPOSER_NAMES=()
  _HGR_COMPOSER_SPECS=""
  n="${#USER_ARGS[@]}"; i=0
  while [ "$i" -lt "$n" ]; do
    a="${USER_ARGS[$i]}"
    case "$a" in
      *[[:cntrl:]]*)
        UNCHECKED_REASON="an argument with a line break or another control character is not understood by the check (composer)"
        return 1 ;;
      '') _hgr_composer_nu ""; return 1 ;;
      --ignore-platform-req=*)
        v="${a#--ignore-platform-req=}"
        _hgr_composer_match "$_HGR_COMPOSER_PREQ_ERE" "$v"; rc=$?
        [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: an argument could not be read"; return 1; }
        [ "$rc" -eq 0 ] || { _hgr_composer_nu "$a"; return 1; } ;;
      -*)
        case "$_HGR_COMPOSER_FLAGS" in
          *" $a "*) ;;
          *) _hgr_composer_nu "$a"; return 1 ;;
        esac ;;
      *)
        _hgr_composer_spec "$a" || return 1
        _HGR_COMPOSER_NAMES+=("$_HGR_COMPOSER_NAME")
        _HGR_COMPOSER_SPECS="${_HGR_COMPOSER_SPECS:+$_HGR_COMPOSER_SPECS, }$_HGR_COMPOSER_NAME"
        label="${label:+$label, }$a" ;;
    esac
    i=$((i + 1))
  done
  if [ -z "$label" ]; then USAGE_MSG="no package given"; return 2; fi
  PKG_LABEL="$label"
  return 0
}

# _hgr_composer_gpkgs <file> <M|I> — the global packages of a Composer home:
# its composer.json (M) or vendor/composer/installed.json (I). Global plugins
# run with the real install but not with the check, so an installed global
# package of type composer-plugin stops the run (D§16.3 (b), 2026-12-03: a
# global package that is not a plugin does not run in Composer and no longer
# stops). M only reads the manifest and sets _HGR_COMPOSER_GREQ: "S" when it
# requires packages, "V" when it also sets its own vendor folder, "" when it
# requires none; _hgr_composer_globals decides from that whether the list of
# installed packages must be there. A missing file passes.
_hgr_composer_gpkgs() {
  local f="$1" shown out rc d="$TMP/composer"
  [ "$2" != M ] || _HGR_COMPOSER_GREQ=""
  [ -e "$f" ] || [ -L "$f" ] || return 0
  shown="$f"
  case "$f" in "$HOME"/*) shown="~${f#"$HOME"}" ;; esac
  rc=0
  if [ "$2" = M ]; then
    out="$(jq -r '
      def some($k): (.[$k] // {}) | if type == "object" then length > 0 else error("\($k) is not an object") end;
      if type != "object" then error("not a JSON object")
      elif ((.config // {}) | type) != "object" then error("config is not an object")
      elif some("require") or some("require-dev") then
        (if (.config // {}) | has("vendor-dir") then "V" else "S" end)
      else "" end' "$f" 2> "$d/global.err")" || rc=$?
  else
    out="$(jq -r '
      def clean: tostring | gsub("[[:cntrl:]]"; "?");
      (if type == "array" then . elif type == "object" then (.packages // []) else error("not a JSON object") end)
      | if type == "array" then . else error("packages is not a list") end
      | [ .[] | if type == "object" then . else error("an entry is not an object") end
          | select((.type // "" | tostring | ascii_downcase) == "composer-plugin")
          | (.name // "(no name)" | clean) ][0] // ""' "$f" 2> "$d/global.err")" || rc=$?
  fi
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="your global Composer configuration ($shown) could not be read: $(hg_first_line "$d/global.err" '.')"
    return 1
  fi
  if [ "$2" = M ]; then
    case "$out" in
      ''|S|V) _HGR_COMPOSER_GREQ="$out"; return 0 ;;
      *) UNCHECKED_REASON="your global Composer configuration ($shown) could not be read"; return 1 ;;
    esac
  fi
  [ -n "$out" ] || return 0
  UNCHECKED_REASON="$shown installs the global Composer plugin '$out', which the check runs without; not covered"
  return 1
}

# _hgr_composer_globals — D§5.7: the user's global Composer configuration
# stops the run when it can change what is resolved; so do global packages
# that may be plugins (_hgr_composer_gpkgs).
_hgr_composer_globals() {
  local f h homes=() files=() shown out rc key d="$TMP/composer"
  if [ -n "${COMPOSER_HOME:-}" ]; then
    homes=("$COMPOSER_HOME")
  else
    [ -n "${XDG_CONFIG_HOME:-}" ] && homes+=("$XDG_CONFIG_HOME/composer")
    homes+=("$HOME/.config/composer" "$HOME/.composer")
  fi
  for h in "${homes[@]}"; do files+=("$h/config.json"); done
  for f in "${files[@]}"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    shown="$f"
    case "$f" in "$HOME"/*) shown="~${f#"$HOME"}" ;; esac
    rc=0
    out="$(jq -r '
      if type != "object" then error("not a JSON object")
      elif has("repositories") then "R"
      else ((.config // {}) | if type == "object" then keys[] else "config" end)
      end' "$f" 2> "$d/global.err")" || rc=$?
    if [ "$rc" -ne 0 ]; then
      UNCHECKED_REASON="your global Composer configuration ($shown) could not be read: $(hg_first_line "$d/global.err" '.')"
      return 1
    fi
    if [ "$out" = R ]; then
      UNCHECKED_REASON="your global Composer configuration adds package repositories ($shown); the check runs with an empty Composer home and would not see them"
      return 1
    fi
    while IFS= read -r key; do
      [ -n "$key" ] || continue
      case "$_HGR_COMPOSER_HARMLESS" in *" $key "*) continue ;; esac
      case "$key" in *[[:cntrl:]]*) key="(a key with a control character)" ;; esac
      UNCHECKED_REASON="your global Composer configuration sets '$key' ($shown), which may change what gets installed; the check runs with an empty Composer home"
      return 1
    done <<EOF
$out
EOF
  done
  # Global packages: the list of installed ones decides (D§16.3 (b)). When
  # the global composer.json requires packages and that list is missing, or
  # may lie elsewhere (its own vendor-dir, COMPOSER_VENDOR_DIR), whether one
  # is a plugin cannot be told: the run stops (fail closed).
  for h in "${homes[@]}"; do
    _hgr_composer_gpkgs "$h/composer.json" M || return 1
    if [ -n "$_HGR_COMPOSER_GREQ" ]; then
      shown="$h/composer.json"
      case "$shown" in "$HOME"/*) shown="~${shown#"$HOME"}" ;; esac
      if [ "$_HGR_COMPOSER_GREQ" = V ]; then
        UNCHECKED_REASON="$shown requires global packages and sets its own vendor-dir; the check reads which of them are Composer plugins only from vendor/composer/installed.json; not covered"
        return 1
      fi
      if [ -n "${COMPOSER_VENDOR_DIR:-}" ]; then
        UNCHECKED_REASON="$shown requires global packages and COMPOSER_VENDOR_DIR is set; the check reads which of them are Composer plugins only from vendor/composer/installed.json; not covered"
        return 1
      fi
      f="$h/vendor/composer/installed.json"
      if [ ! -e "$f" ] && [ ! -L "$f" ]; then
        UNCHECKED_REASON="$shown requires global packages, but the list of installed ones (vendor/composer/installed.json) is missing; the check cannot tell whether one is a Composer plugin, which the check runs without; not covered"
        return 1
      fi
    fi
    _hgr_composer_gpkgs "$h/vendor/composer/installed.json" I || return 1
  done
  return 0
}

# _hgr_composer_svnstate <file> — what ~/.subversion is now: "absent",
# "other", or "dir" followed by the names directly in it.
_hgr_composer_svnstate() {
  local s="$HOME/.subversion"
  if [ ! -e "$s" ] && [ ! -L "$s" ]; then
    printf 'absent\n' > "$1" || return 1
  elif [ -d "$s" ] && [ ! -L "$s" ]; then
    { printf 'dir\n' && LC_ALL=C ls -A1 "$s"; } > "$1" 2> "$TMP/composer/svn.err" || return 1
  else
    printf 'other\n' > "$1" || return 1
  fi
  return 0
}

# complete = README.txt, config, servers regular files and auth a folder.
_hgr_composer_svn_complete() {
  local s="$HOME/.subversion" f
  [ -d "$s" ] && [ ! -L "$s" ] || return 1
  for f in README.txt config servers; do
    [ -f "$s/$f" ] && [ ! -L "$s/$f" ] || return 1
  done
  [ -d "$s/auth" ] && [ ! -L "$s/auth" ] || return 1
  return 0
}

# _hgr_composer_msg <file> — Composer's message by the rules of D§5.7.
_hgr_composer_msg() {
  LC_ALL=C awk '
    function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++)
        if (index(line[i], "Could not find a matching version of package")) { print trim(line[i]); exit }
      for (i = 1; i <= NR; i++) {
        if (trim(line[i]) !~ /^Problem 1$/) continue
        for (j = i + 1; j <= NR; j++) {
          t = trim(line[j])
          if (t ~ /^- /) {
            msg = substr(t, 3)
            for (k = j + 1; k <= NR; k++) {
              u = trim(line[k])
              if (u == "" || u ~ /^- / || u ~ /^Problem [0-9]+$/ || u ~ /^Installation failed/ || line[k] !~ /^[ \t]/) break
              msg = msg " " u
            }
            print msg; exit
          }
        }
      }
      for (i = 1; i <= NR; i++)
        if (index(line[i], "curl error")) { print trim(line[i]); exit }
      for (i = 1; i <= NR; i++) {
        if (trim(line[i]) !~ /^In [^ ]+\.php line [0-9]+:$/) continue
        for (j = i + 1; j <= NR; j++) { t = trim(line[j]); if (t != "") { print t; exit } }
      }
      for (i = NR; i >= 1; i--) {
        t = trim(line[i])
        if (t == "" || t ~ /^require \[/) continue
        if (t ~ /^Plugins have been disabled/ || t ~ /^Installation failed, / || t ~ /^Do not run Composer as root/) continue
        print t; exit
      }
    }' "$1"
}

# _hgr_composer_problems <file> — "<problems> <items> <requires>": how many
# "Problem N" headers, "- " items under them and " requires " clauses in them.
_hgr_composer_problems() {
  LC_ALL=C awk '
    function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    { t = trim($0) }
    t ~ /^Problem [0-9]+$/ { p++; inp = 1; next }
    t == "" || t ~ /^Installation failed/ || $0 !~ /^[ \t]/ { inp = 0; next }
    inp {
      if (t ~ /^- /) it++
      s = " " t " "
      while ((k = index(s, " requires ")) > 0) { r++; s = substr(s, k + 9) }
    }
    END { printf "%d %d %d\n", p, it, r }' "$1"
}

# _hgr_composer_refused <message> <file> — Composer >= 2.9 refusing for
# advisories (V9), recognised in the message of rule 2, and only when the
# Problem text names nothing else: one problem, one item, one requirement
# (F5). Sets the reason and hint and returns 0; 1 otherwise.
_hgr_composer_refused() {
  local m="$1" pkg="" ids rest counts
  case "$m" in *"affected by security advisories"*) ;; *) return 1 ;; esac
  counts="$(_hgr_composer_problems "$2")" || return 1
  [ "$counts" = "1 1 1" ] || return 1
  case "$m" in
    *"found "*"["*)
      rest="${m#*found }"; pkg="${rest%%[[]*}"
      case "$pkg" in *[!A-Za-z0-9_./-]*) pkg="" ;; esac ;;
  esac
  [ -n "$pkg" ] || pkg="the package"
  ids="$(printf '%s\n' "$m" | LC_ALL=C grep -o -E '"[A-Z]+-[A-Za-z0-9-]+"' | tr -d '"' | head -n 3 | paste -s -d ',' - | sed 's/,/, /g')" || ids=""
  UNCHECKED_REASON="Composer itself refuses $pkg: every version that matches has known security advisories${ids:+ ($ids)}"
  UNCHECKED_HINT="Composer would refuse the install as well — --allow-unchecked does not change that; choose another version"
  return 0
}

# _hgr_composer_content <composer.json> — the stops on the project's own
# manifest (F1 plugins, F2 repositories), run after the copy and before
# Composer. Sets _HGR_COMPOSER_HOSTS to the hosts of the composer-type
# repositories it declares and _HGR_COMPOSER_FLEX to 1 when the project pins
# Symfony through Flex (applied by _hgr_composer_flexpin after these stops);
# returns 1 with the reason on a stop. The plugins it allows outside the
# inert list do not stop here: they are collected for _hgr_composer_apbefore
# and _hgr_composer_apafter (D§16.3, 2026-12-04) — _HGR_COMPOSER_APN the
# named ones (lower case, one per line), _HGR_COMPOSER_APW the wildcard forms
# ('*' for allow-plugins true or not a table), _HGR_COMPOSER_APFIRST the stop
# for the first of them. Output of the jq program, one line each, in this
# order:
#   F | M | B | V | T | R<TAB>type | P<TAB>plugin | W<TAB>pattern | H<TAB>host
# B: extra.bamarni-bin; V: config.vendor-dir; T: the project is a plugin itself.
_hgr_composer_content() {
  local f="$1" d="$TMP/composer" out rc kind val line tab=$'\t' nl=$'\n'
  _HGR_COMPOSER_HOSTS=" "
  _HGR_COMPOSER_FLEX=0
  _HGR_COMPOSER_APN=""; _HGR_COMPOSER_APW=""; _HGR_COMPOSER_APFIRST=""
  _HGR_COMPOSER_BIN=0; _HGR_COMPOSER_VDIR=0; _HGR_COMPOSER_APROOT=0
  _HGR_COMPOSER_TRUSTED=""
  rc=0
  out="$(jq -r --arg inert "$_HGR_COMPOSER_INERT" '
    def clean: tostring | gsub("[[:cntrl:]]"; "?");
    def obj: if type == "object" then . else {} end;
    if type != "object" then error("not a JSON object") else . end
    | (.extra | obj) as $x
    | ($x.symfony | obj | has("require")) as $flex
    | ($x | has("bamarni-bin")) as $bin
    | (.repositories // [] | if type == "array" then . elif type == "object" then [.[]] else ["(not a list)"] end) as $repos
    | (.config | obj | ."allow-plugins") as $ap
    | ($inert | split(" ") | map(select(. != ""))) as $ok
    | [ (if $flex then "F" else empty end),
        (if $x | has("merge-plugin") then "M" else empty end),
        (if $bin then "B" else empty end),
        (if .config | obj | has("vendor-dir") then "V" else empty end),
        (.type // "" | tostring | ascii_downcase
         | if . == "composer-plugin" or . == "composer-installer" then "T" else empty end),
        ($repos[]
          | if . == false then empty
            elif type == "object" and (has("type") | not) and length > 0 and all(.[]; . == false) then empty
            elif type == "object" and (.type | type) == "string" and (.type | ascii_downcase) == "composer" then empty
            elif type == "object" and has("type") and .type != null then "R\t\(.type | clean | ascii_downcase)"
            else "R\t(no type)" end),
        (if $ap == null or $ap == false then empty
         elif ($ap | type) == "object" then
           ($ap | to_entries[] | select(.value != false)
            | select((.key as $k | $ok | any(. == $k) | not)
                     or (.key == "bamarni/composer-bin-plugin" and $bin))
            | if .key | contains("*") then "W\t\(.key | clean)"
              else "P\t\(.key | ascii_downcase | clean)" end)
         else "W\t*" end),
        ($repos[] | objects | select((.type | type) == "string" and (.type | ascii_downcase) == "composer")
          | (.url // "" | tostring | ascii_downcase
             | [capture("^https?://([^/?#]*@)?(?<h>[^/:?#@]+)") | .h][0] // empty)
          | "H\t\(clean)")
      ] | .[]' "$f" 2> "$d/content.err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="the project's composer.json could not be read: $(hg_first_line "$d/content.err" '.')"
    return 1
  fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    kind="${line%%"$tab"*}"; val="${line#*"$tab"}"
    case "$kind" in
      F) _HGR_COMPOSER_FLEX=1 ;;
      M) UNCHECKED_REASON="this project merges other composer.json files through the merge plugin (extra.merge-plugin); the check runs without plugins and would resolve another tree; not covered"; return 1 ;;
      R) UNCHECKED_REASON="this project takes packages from a '$val' repository; the scanner checks registry names only; not covered"; return 1 ;;
      B) _HGR_COMPOSER_BIN=1 ;;
      V) _HGR_COMPOSER_VDIR=1 ;;
      T) _HGR_COMPOSER_APROOT=1 ;;
      P|W)
        [ -n "$_HGR_COMPOSER_APFIRST" ] || _HGR_COMPOSER_APFIRST="plugin '$val' $_HGR_COMPOSER_AP_OLD"
        if [ "$kind" = P ]; then _HGR_COMPOSER_APN="$_HGR_COMPOSER_APN$val$nl"
        else _HGR_COMPOSER_APW="$_HGR_COMPOSER_APW$val$nl"; fi ;;
      H) _HGR_COMPOSER_HOSTS="$_HGR_COMPOSER_HOSTS$val " ;;
      *) UNCHECKED_REASON="internal: the project's composer.json could not be read"; return 1 ;;
    esac
  done <<EOF
$out
EOF
  return 0
}

# _hgr_composer_aphit <file> <reason prefix> — the first package of a
# composer.lock (packages, packages-dev) or a vendor/composer/installed.json
# (Composer 2 object or Composer 1 list) that an allowed plugin can be and
# that the user does not trust: "N<TAB>name" for a name in _HGR_COMPOSER_APN
# (case ignored), with a wildcard form "W<TAB>name" for any package of plugin
# type outside the inert list (bamarni/composer-bin-plugin left out with
# extra.bamarni-bin). Sets _HGR_COMPOSER_HIT ("" when none) and adds the
# trusted ones found (exact name in _HG_TRUST_LIST) to _HGR_COMPOSER_TRUSTED
# (one per line); 1 with the reason when unreadable.
_hgr_composer_aphit() {
  local f="$1" d="$TMP/composer" ok="$_HGR_COMPOSER_INERT" wild=false rc=0 out line nl=$'\n'
  [ -z "$_HGR_COMPOSER_APW" ] || wild=true
  [ "$_HGR_COMPOSER_BIN" != 1 ] || ok="${ok/ bamarni\/composer-bin-plugin / }"
  out="$(jq -r --arg names "$_HGR_COMPOSER_APN" --argjson wild "$wild" --arg ok "$ok" \
    --arg trusted "${_HG_TRUST_LIST:- }" '
    def clean: tostring | gsub("[[:cntrl:]]"; "?");
    def list($k): (.[$k] // []) | if type == "array" then . else error("\($k) is not a list") end;
    ($names | split("\n") | map(select(. != ""))) as $nl
    | ($ok | split(" ") | map(select(. != ""))) as $okl
    | ($trusted | split(" ") | map(select(. != ""))) as $tl
    | (if type == "array" then . elif type == "object" then list("packages") + list("packages-dev")
       else error("not a JSON object") end)
    | [ .[]
        | if type == "object" and (.name | type) == "string" then . else error("an entry without a name") end
        | (.name | ascii_downcase) as $n
        | (.type // "" | tostring | ascii_downcase) as $t
        | if any($nl[]; . == $n) then {k: "N", n: $n}
          elif $wild and ($t == "composer-plugin" or $t == "composer-installer") and (any($okl[]; . == $n) | not)
            then {k: "W", n: $n}
          else empty end
        | .t = (.n as $x | any($tl[]; . == $x)) ]
    | ([ .[] | select(.t | not) ][0] | if . == null then "" else "\(.k)\t\(.n | clean)" end),
      (.[] | select(.t) | "T\t\(.n | clean)")' "$f" 2> "$d/plugins.err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="$2: $(hg_first_line "$d/plugins.err" '.')"
    return 1
  fi
  _HGR_COMPOSER_HIT="${out%%"$nl"*}"
  while IFS= read -r line; do
    case "$line" in
      T$'\t'*)
        line="${line#T?}"
        case "$nl$_HGR_COMPOSER_TRUSTED" in
          *"$nl$line$nl"*) ;;
          *) _HGR_COMPOSER_TRUSTED="$_HGR_COMPOSER_TRUSTED$line$nl" ;;
        esac ;;
    esac
  done <<EOF
$out
EOF
  return 0
}

# _hgr_composer_apbefore — the allowed plugins outside the inert list, before
# Composer runs (D§16.3, 2026-12-04). Composer loads plugins from the
# project's vendor/composer/installed.json and installs what composer.lock
# lists, so an untrusted plugin found in either stops as before (with a hint
# how to trust it); a trusted one is collected for the warning. Absence is
# shown only with a composer.lock and the default vendor folder; without a
# lockfile, with config.vendor-dir or COMPOSER_VENDOR_DIR, or when the project
# is a plugin itself, every such plugin stops as before (fail closed), trusted
# or not. A wildcard form counts as allowing every plugin.
_hgr_composer_apbefore() {
  local l="$PROJ_COPY_CWD/composer.lock" f why="" hit p
  [ -n "$_HGR_COMPOSER_APN$_HGR_COMPOSER_APW" ] || return 0
  if [ "$_HGR_COMPOSER_APROOT" = 1 ]; then
    why="this project is a Composer plugin itself"
  elif [ "$_HGR_COMPOSER_VDIR" = 1 ] || [ -n "${COMPOSER_VENDOR_DIR:-}" ]; then
    why="this project installs its packages into its own vendor folder (config.vendor-dir or COMPOSER_VENDOR_DIR), where the check does not look for plugins"
  elif [ ! -f "$l" ] || [ -L "$l" ]; then
    why="this project has no composer.lock, so the check cannot tell which plugins are installed"
  fi
  if [ -n "$why" ]; then
    UNCHECKED_REASON="$_HGR_COMPOSER_APFIRST"
    case "${_HG_TRUST_LIST:- }" in
      ' ') ;;
      *) UNCHECKED_HINT="trusting a plugin in your hiveguard settings does not lift this stop: $why" ;;
    esac
    return 1
  fi
  _hgr_composer_aphit "$l" "the project's composer.lock could not be read" || return 1
  hit="$_HGR_COMPOSER_HIT"
  if [ -z "$hit" ]; then
    f="$PROJ_TOP${PROJ_COPY_CWD#"$PROJ_COPY"}/vendor/composer/installed.json"
    if [ -e "$f" ] || [ -L "$f" ]; then
      _hgr_composer_aphit "$f" "the project's vendor/composer/installed.json could not be read" || return 1
      hit="$_HGR_COMPOSER_HIT"
    fi
  fi
  p="${hit#?$'\t'}"
  case "$hit" in
    '') return 0 ;;
    N$'\t'*) UNCHECKED_REASON="plugin '$p' $_HGR_COMPOSER_AP_OLD" ;;
    *) UNCHECKED_REASON="plugin '${_HGR_COMPOSER_APW%%$'\n'*}' $_HGR_COMPOSER_AP_OLD" ;;
  esac
  _hgr_composer_trusthow "$p"
  UNCHECKED_HINT="$_HGR_COMPOSER_HOW"
  return 1
}

# _hgr_composer_trusthow <name> — _HGR_COMPOSER_HOW: the hint that says how
# to trust the plugin <name> in the user's own hiveguard settings (the exact
# line, keeping the names already trusted); empty when <name> is not a valid
# package name.
_hgr_composer_trusthow() {
  local l="${_HG_TRUST_LIST:- }" rc
  _HGR_COMPOSER_HOW=""
  _hgr_composer_match "$_HGR_COMPOSER_NAME_ERE" "$1"; rc=$?
  [ "$rc" -eq 0 ] || return 0
  l="${l# }"; l="${l% }"
  _HGR_COMPOSER_HOW="to trust it, put this line in your hiveguard settings (${_HG_TRUST_CFG:-$_HGR_COMPOSER_CFG}): composer_trusted_plugins=${l:+$l }$1"
  return 0
}

# _hgr_composer_apafter <count> — the same plugins in the resolved tree: an
# untrusted one that arrives with this add runs at install (php-http/discovery
# then adds packages of its own) and stops; a trusted one is collected for the
# warning; for the named ones present nowhere, which cannot act,
# _HGR_COMPOSER_APNOTES gets the dim lines that say so.
_hgr_composer_apafter() {
  local p how hint names="" n=0 w="" wn=0 nl=$'\n'
  _HGR_COMPOSER_APNOTES=()
  [ -n "$_HGR_COMPOSER_APN$_HGR_COMPOSER_APW" ] || return 0
  _hgr_composer_aphit "$PROJ_NEW_LOCK" "composer wrote a lockfile the check cannot read" || return 1
  if [ -n "$_HGR_COMPOSER_HIT" ]; then
    p="${_HGR_COMPOSER_HIT#?$'\t'}"
    how="in allow-plugins"; hint=""
    case "$_HGR_COMPOSER_HIT" in
      W*) how="in allow-plugins ('${_HGR_COMPOSER_APW%%$'\n'*}')"; hint=", ahead of the wildcard entry" ;;
    esac
    UNCHECKED_REASON="plugin '$p' arrives with this install (one of the $1 packages of the checked tree) and this project allows it $how; it runs at install and may add packages the check cannot see; not covered"
    if [ "$p" = php-http/discovery ]; then
      UNCHECKED_HINT="to make the result predictable, set \"$p\": false in config.allow-plugins of composer.json$hint, or require the HTTP client and PSR-17 factory packages yourself (such as symfony/http-client and nyholm/psr7)"
    else
      UNCHECKED_HINT="to make the result predictable, set \"$p\": false in config.allow-plugins of composer.json$hint if this project does not need the plugin"
    fi
    _hgr_composer_trusthow "$p"
    [ -z "$_HGR_COMPOSER_HOW" ] || UNCHECKED_HINT="$UNCHECKED_HINT$nl$_HGR_COMPOSER_HOW"
    return 1
  fi
  # The named plugins that are present are all trusted (any other one
  # stopped above): the rest are absent.
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$nl$_HGR_COMPOSER_TRUSTED" in *"$nl$p$nl"*) continue ;; esac
    names="${names:+$names, }'$p'"; n=$((n + 1))
  done <<EOF
$_HGR_COMPOSER_APN
EOF
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    w="${w:+$w, }'$p'"; wn=$((wn + 1))
  done <<EOF
$_HGR_COMPOSER_APW
EOF
  if [ "$n" -eq 1 ]; then
    _HGR_COMPOSER_APNOTES+=("plugin $names is $_HGR_COMPOSER_AP_ABSENT; it cannot act")
  elif [ "$n" -gt 1 ]; then
    _HGR_COMPOSER_APNOTES+=("plugins $names are $_HGR_COMPOSER_AP_ABSENT; they cannot act")
  fi
  if [ "$wn" -gt 0 ] && [ -z "$_HGR_COMPOSER_TRUSTED" ]; then
    _HGR_COMPOSER_APNOTES+=("Composer plugins are allowed in this project by $w, but none outside the known harmless ones is installed or part of this install; none can act")
  fi
  return 0
}

# _hgr_composer_flexfield — the next field of _HGR_COMPOSER_FF (fields are
# ":"-prefixed and tab-separated, so that an empty one survives).
_hgr_composer_flexfield() {
  local tab=$'\t'
  _HGR_COMPOSER_FV="${_HGR_COMPOSER_FF%%"$tab"*}"
  _HGR_COMPOSER_FV="${_HGR_COMPOSER_FV#:}"
  case "$_HGR_COMPOSER_FF" in
    *"$tab"*) _HGR_COMPOSER_FF="${_HGR_COMPOSER_FF#*"$tab"}" ;;
    *) _HGR_COMPOSER_FF="" ;;
  esac
}

# _hgr_composer_flexpin — the Symfony Flex pin (D§16.3 (b)). With
# extra.symfony.require, Flex removes from Composer's choice every version
# outside the pin of the Symfony packages its index restricts (probe of
# 2026-12-04: Composer 2.11.3, Flex 2.12.0). The check runs without plugins,
# so it writes the same limit into the copy's composer.json as conflict rules
# ("<X.Y || >=X.Y+1"); the probe found the resolved tree equal to the one a
# Flex-enabled `composer require` locks, name by name. Every form that was not
# probed stops. Sets _HGR_COMPOSER_PIN (empty: no pin applied); 1 with the
# reason. Project mode only; called when the manifest pins (F) or when
# SYMFONY_REQUIRE is set.
_hgr_composer_flexpin() {
  local d="$TMP/composer" j="$PROJ_COPY_CWD/composer.json" l="$PROJ_COPY_CWD/composer.lock"
  local out rc has pin endp allowed fver freq stab sfall env="${SYMFONY_REQUIRE:-}" a u n x y line
  local -a lockarg
  _HGR_COMPOSER_PIN=""
  if [ -f "$l" ]; then lockarg=(--slurpfile lock "$l"); else lockarg=(--argjson lock '[]'); fi
  rc=0
  out="$(jq -r "${lockarg[@]}" '
    def clean: tostring | gsub("[[:cntrl:]]"; "?");
    def obj: if type == "object" then . else {} end;
    def list: if type == "array" then . else [] end;
    if type != "object" then error("not a JSON object") else . end
    | (.extra | obj | .symfony | obj) as $s
    | ($lock[0] | obj) as $l
    | (($l.packages | list) + ($l."packages-dev" | list)) as $lp
    | ((.require | obj) + (."require-dev" | obj)) as $req
    | [ (if $s | has("require") then "1" else "0" end),
        (if ($s.require | type) == "string" then ($s.require | clean) else "(not a string)" end),
        (if $s | has("endpoint") then "1" else "0" end),
        (if (.config | obj | ."allow-plugins" | obj | ."symfony/flex") == true then "1" else "0" end),
        ([$lp[] | objects | select(.name == "symfony/flex") | .version | clean][0] // ""),
        (if $req | has("symfony/flex") then "1" else "0" end),
        (if has("minimum-stability") then (."minimum-stability" | clean) else "" end),
        (if ($req | has("symfony/symfony")) or any($lp[]; type == "object" and .name == "symfony/symfony") then "1" else "0" end)
      ] | map(":" + .) | join("\t")' "$j" 2> "$d/flex.err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="the project's composer.json could not be read: $(hg_first_line "$d/flex.err" '.')"
    return 1
  fi
  _HGR_COMPOSER_FF="$out"
  _hgr_composer_flexfield; has="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; pin="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; endp="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; allowed="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; fver="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; freq="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; stab="$_HGR_COMPOSER_FV"
  _hgr_composer_flexfield; sfall="$_HGR_COMPOSER_FV"
  case "$env" in *[[:cntrl:]]*) env="(a value with a control character)" ;; esac

  if [ "$has" != 1 ]; then
    # SYMFONY_REQUIRE alone: Flex would apply it, but its handling of a bare
    # Symfony name reads composer.json only (not probed) — stop when Flex
    # may run here; without Flex there is no pin.
    [ -n "$env" ] || return 0
    if [ "$allowed" = 1 ] || [ -n "$fver" ] || [ "$freq" = 1 ]; then
      UNCHECKED_REASON="SYMFONY_REQUIRE is set and this project uses the Flex plugin; the check applies a Symfony pin only from extra.symfony.require in composer.json; not covered"
      return 1
    fi
    return 0
  fi
  if [ -n "$env" ] && [ "$env" != "$pin" ]; then
    UNCHECKED_REASON="SYMFONY_REQUIRE ('$env') differs from this project's extra.symfony.require ('$pin'); the check cannot tell which pin Flex applies; not covered"
    return 1
  fi
  if [ "$endp" = 1 ] || [ -n "${SYMFONY_ENDPOINT+x}" ]; then
    UNCHECKED_REASON="this project or SYMFONY_ENDPOINT points Flex at another index; the check reads only the default Symfony Flex index; not covered"
    return 1
  fi
  if [ "$allowed" != 1 ] || [ -z "$fver" ]; then
    UNCHECKED_REASON="$_HGR_COMPOSER_FLEX_NORUN"
    return 1
  fi
  _hgr_composer_match '^[vV]?2\.12\.[0-9]+$' "$fver"; rc=$?
  [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: the project's composer.lock could not be read"; return 1; }
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="this project locks Symfony Flex $fver; the check reproduces the Symfony pin of Flex 2.12 only; not covered"
    return 1
  fi
  _hgr_composer_match '^[0-9]\.(0|[1-9][0-9]*)\.\*$' "$pin"; rc=$?
  [ "$rc" -le 1 ] || { UNCHECKED_REASON="internal: the project's composer.json could not be read"; return 1; }
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="this project pins Symfony versions through Flex as '$pin'; the check applies only the form X.Y.* (such as 8.1.*); not covered"
    return 1
  fi
  if [ -n "$stab" ] && [ "$stab" != stable ]; then
    UNCHECKED_REASON="this project sets minimum-stability '$stab'; the check applies the Flex pin only with stable packages; not covered"
    return 1
  fi
  if [ "$sfall" = 1 ]; then
    UNCHECKED_REASON="this project requires symfony/symfony, which Flex treats apart from its pin; not covered"
    return 1
  fi
  # Composer before 2.9 with Flex: --prefer-lowest changes Flex's filter.
  for a in "${USER_ARGS[@]}"; do
    if [ "$a" = --prefer-lowest ]; then
      UNCHECKED_REASON="--prefer-lowest with a Flex pin is not covered by the check"
      return 1
    fi
  done

  # The index, fetched as data: no plugin code runs.
  hg_need curl || return 1
  mkdir -p "$d/flex" || { UNCHECKED_REASON="internal: the temporary folder could not be prepared"; return 1; }
  n=0
  for u in $_HGR_COMPOSER_FLEX_URLS; do
    n=$((n + 1))
    rc=0
    run_bounded "$HG_TIMEOUT" "$d/flex/curl.out" "$d/flex/curl.err" \
      curl -q -fsSL --proto =https -o "$d/flex/index.$n.json" "$u" || rc=$?
    if [ "$rc" -ne 0 ]; then
      if [ "$rc" -eq 124 ]; then a="the download took longer than ${HG_TIMEOUT}s"
      else a="$(hg_first_line "$d/flex/curl.err" '^curl:')"; [ -n "$a" ] || a="exit $rc"; fi
      UNCHECKED_REASON="the Symfony Flex index could not be fetched ($a); the check needs it to apply this project's Symfony pin"
      return 1
    fi
    if [ ! -f "$d/flex/index.$n.json" ] || [ -L "$d/flex/index.$n.json" ]; then
      UNCHECKED_REASON="the Symfony Flex index could not be fetched (the download was empty); the check needs it to apply this project's Symfony pin"
      return 1
    fi
  done

  x="${pin%%.*}"; y="${pin#*.}"; y="${y%%.*}"
  line="$x.$y"; y=$((y + 1))
  # The verdict: an overlap with the project's own conflict rules, or a
  # restricted package locked outside the pin (Flex keeps a locked version;
  # the conflict rule would not), stops. The bridge keeps its versions below
  # 6.4 under Flex.
  rc=0
  out="$(jq -r --arg line "$line" --slurpfile main "$d/flex/index.1.json" --slurpfile contrib "$d/flex/index.2.json" \
    "${lockarg[@]}" "$_HGR_COMPOSER_FLEX_SET"'
    flexset as $set
    | (.conflict // {} | if type == "object" then . else error("conflict is not an object") end) as $c
    | ($lock[0] // {} | if type == "object" then . else {} end) as $l
    | ([$set[] | select(. as $n | $c | has($n))][0]) as $ov
    | ([ ((($l.packages // []) + ($l."packages-dev" // [])) | if type == "array" then .[] else empty end) | objects
         | select(.name as $n | $set | any(. == $n))
         | (.version | tostring) as $v | ($v | sub("^[vV]"; "")) as $w
         | select($w | startswith($line + ".") | not)
         | select((.name == "symfony/psr-http-message-bridge" and ($w | test("^([0-5]\\.|6\\.[0-3]\\.)"))) | not)
         | "L\t\(.name | clean)\t\($v | clean)" ][0]) as $lk
    | if $ov != null then "C\t\($ov | clean)" elif $lk != null then $lk else "OK" end' \
    "$j" 2> "$d/flex.err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    # jq names the input file first; that path is dropped before the cut.
    sed -e 's/^jq: error (at .*:[0-9]*): //' "$d/flex.err" > "$d/flex.err2" 2> /dev/null || : > "$d/flex.err2"
    a="$(hg_first_line "$d/flex.err2" '.')"
    UNCHECKED_REASON="the Symfony Flex index could not be read: $a"
    return 1
  fi
  case "$out" in
    OK) ;;
    C$'\t'*) UNCHECKED_REASON="this project's composer.json already declares a conflict for ${out#C?}; the check cannot add the Flex pin to it; not covered"; return 1 ;;
    L$'\t'*)
      out="${out#L?}"
      UNCHECKED_REASON="composer.lock holds ${out%%$'\t'*} ${out#*$'\t'}, outside this project's Symfony pin $pin; Flex keeps it and the check cannot; not covered"
      return 1 ;;
    *) UNCHECKED_REASON="internal: the Symfony Flex index could not be read"; return 1 ;;
  esac
  rc=0
  jq --arg line "$line" --arg next "$x.$y" --slurpfile main "$d/flex/index.1.json" --slurpfile contrib "$d/flex/index.2.json" \
    "$_HGR_COMPOSER_FLEX_SET"'
    flexset as $set
    | .conflict = ((.conflict // {}) + ($set | map({key: ., value:
        (if . == "symfony/psr-http-message-bridge" then ">=6.4, <\($line) || >=\($next)"
         else "<\($line) || >=\($next)" end)}) | from_entries))' \
    "$j" > "$d/flex/composer.json" 2> "$d/flex.err" || rc=$?
  if [ "$rc" -ne 0 ] || ! mv "$d/flex/composer.json" "$j"; then
    UNCHECKED_REASON="internal: the Flex pin could not be written into the copy"
    return 1
  fi
  _HGR_COMPOSER_PIN="$pin"
  return 0
}

# _hgr_composer_lockline <line> — the verdict of the lockfile check: sets
# _HGR_COMPOSER_MIN on "OK", the reason otherwise.
_hgr_composer_lockline() {
  local line="$1" tab=$'\t' kind name det
  _HGR_COMPOSER_MIN=""
  kind="${line%%"$tab"*}"
  case "$kind" in
    OK) _HGR_COMPOSER_MIN="${line#*"$tab"}"; return 0 ;;
    D|N|T|H) ;;
    *) UNCHECKED_REASON="composer wrote a lockfile the check cannot read"; return 1 ;;
  esac
  name="${line#*"$tab"}"; det="${name#*"$tab"}"; name="${name%%"$tab"*}"
  case "$kind" in
    D) UNCHECKED_REASON="composer resolved $name to the development version $det; the scanner cannot match a branch to advisories; not covered" ;;
    N) UNCHECKED_REASON="$name has no downloadable archive in the lockfile (a source checkout or no dist); the scanner checks registry packages only; not covered" ;;
    T) UNCHECKED_REASON="$name is locked to a '$det' dist; the scanner checks registry packages only; not covered" ;;
    H) UNCHECKED_REASON="$name is downloaded from $det, neither a Packagist download host nor a composer repository this project declares; not covered" ;;
  esac
  return 1
}

# ---------------------------------------------------------------------------
# hg_resolve_composer
# ---------------------------------------------------------------------------
hg_resolve_composer() {
  local d="$TMP/composer" rc hidden=0 msg min out n p
  local -a cmd
  hg_need composer || return 1
  hg_need jq || return 1
  if [ -n "${COMPOSER+x}" ]; then
    UNCHECKED_REASON="the COMPOSER variable points Composer at another manifest; not covered"
    return 1
  fi
  # COMPOSER_NO_SECURITY_BLOCKING is inherited unchanged by the check and the
  # install (D§5.7): both see the same set of versions.
  mkdir -p "$d/home" "$d/cache" || { UNCHECKED_REASON="internal: the temporary folder could not be prepared"; return 1; }
  _hgr_composer_globals || return 1

  # The throwaway project (plan §2.5): the copy, or an empty folder.
  hg_project_prepare composer || return 1
  if [ "${PROJ_MODE:-}" = none ]; then
    hg_project_empty composer || return 1
  fi
  [ "${PROJ_MODE:-}" = project ] || [ "${PROJ_MODE:-}" = none ] || {
    UNCHECKED_REASON="internal: the project helper gave no mode"; return 1; }
  _HGR_COMPOSER_HOSTS=" "
  _HGR_COMPOSER_PIN=""
  _HGR_COMPOSER_TRUSTED=""
  if [ "$PROJ_MODE" = project ]; then
    _hgr_composer_content "$PROJ_COPY_CWD/composer.json" || return 1
    # Allowed plugins: installed ones stop now, arriving ones after the resolve.
    _hgr_composer_apbefore || return 1
    # The Symfony pin (D§16.3 (b)): applied to the copy, or a stop.
    if [ "$_HGR_COMPOSER_FLEX" = 1 ] || [ -n "${SYMFONY_REQUIRE:-}" ]; then
      _hgr_composer_flexpin || return 1
    fi
  fi

  # svn (D§5.7, C2): hidden for this one call when ~/.subversion is missing
  # or incomplete; the state of the folder is recorded either way.
  _hgr_composer_svnstate "$d/svn.before" || {
    UNCHECKED_REASON="internal: ~/.subversion could not be read"; return 1; }
  cmd=(env -u COMPOSER "COMPOSER_HOME=$d/home" "COMPOSER_CACHE_DIR=$d/cache")
  if type -P svn > /dev/null 2>&1 && ! _hgr_composer_svn_complete; then
    hidden=1
    mkdir -p "$d/nosvn" && printf '#!/bin/sh\nexit 127\n' > "$d/nosvn/svn" && chmod 755 "$d/nosvn/svn" || {
      UNCHECKED_REASON="internal: the temporary folder could not be prepared"; return 1; }
    cmd+=("PATH=$d/nosvn:$PATH")
  fi
  # Flex sets this for Composer 2.9 and later at every run it takes part in.
  [ -z "$_HGR_COMPOSER_PIN" ] || cmd+=("COMPOSER_PREFER_DEV_OVER_PRERELEASE=1")
  cmd+=(composer require --no-install --no-scripts --no-plugins --no-interaction "${USER_ARGS[@]}")

  rc=0
  run_bounded "$HG_TIMEOUT" "$d/resolve.out" "$d/resolve.err" _hgr_composer_in "$PROJ_COPY_CWD" "${cmd[@]}" || rc=$?

  # A write into ~/.subversion is reported whatever Composer's exit.
  _hgr_composer_svnstate "$d/svn.after" || {
    UNCHECKED_REASON="internal: ~/.subversion could not be read"; return 1; }
  if ! cmp -s "$d/svn.before" "$d/svn.after"; then
    if [ "$(sed -n 1p "$d/svn.before")" = absent ]; then
      UNCHECKED_REASON="internal: the check created ~/.subversion"
    else
      UNCHECKED_REASON="internal: the check wrote into ~/.subversion"
    fi
    UNCHECKED_HINT=""
    return 1
  fi

  if [ "$rc" -ne 0 ]; then
    if [ "$rc" -eq 124 ]; then
      hg_resolve_failed composer "$rc" ""
      if [ "$hidden" = 1 ]; then UNCHECKED_HINT="$_HGR_COMPOSER_SVN_HINT"; fi
      return 1
    fi
    msg=""
    if cat "$d/resolve.err" "$d/resolve.out" > "$d/msg.txt"; then
      msg="$(_hgr_composer_msg "$d/msg.txt")" || msg=""
    fi
    if _hgr_composer_refused "$msg" "$d/msg.txt"; then return 1; fi
    hg_resolve_failed composer "$rc" "$msg"
    if [ "$hidden" = 1 ]; then UNCHECKED_HINT="$_HGR_COMPOSER_SVN_HINT"
    elif [ -n "$_HGR_COMPOSER_PIN" ]; then
      UNCHECKED_HINT="the check limited Symfony packages to $_HGR_COMPOSER_PIN, as Flex does; a constraint in composer.json outside that pin is not covered"
    fi
    return 1
  fi

  hg_project_settle composer || return 1

  # The lockfile Composer wrote: packages plus packages-dev. Every entry must
  # be a released version (F3) in a zip or tar archive from a Packagist
  # download host or a composer repository the project declares (F2). The
  # first entry that is not gives one line "D|N|T|H<TAB>name<TAB>detail";
  # otherwise "OK<TAB><distinct name@version, metapackages left out>".
  # A metapackage (type metapackage) has no archive and installs no code: it
  # is not stopped and not counted, since the scanner need not list it.
  rc=0
  out="$(jq -r --arg hosts "$_HGR_COMPOSER_DIST_HOSTS$_HGR_COMPOSER_HOSTS" '
    def list($k): (.[$k] // []) | if type == "array" then . else error("\($k) is not a list") end;
    def clean: tostring | gsub("[[:cntrl:]]"; "?");
    def host: (.dist.url // "" | tostring | ascii_downcase
               | [capture("^https?://([^/?#]*@)?(?<h>[^/:?#@]+)") | .h][0]) // "(no host)";
    ($hosts | split(" ") | map(select(. != ""))) as $ok
    | if type != "object" then error("not a JSON object") else . end
    | (list("packages") + list("packages-dev")) as $p
    | if all($p[]; type == "object" and (.name | type) == "string" and (.version | type) == "string")
      then . else error("an entry without a name or a version") end
    | ([ $p[]
         | if (.version | ascii_downcase | test("^dev-|-dev$")) then "D\t\(.name | clean)\t\(.version | clean)"
           elif .type == "metapackage" then empty
           elif (.dist | type) != "object" then "N\t\(.name | clean)\t"
           elif ((.dist.type // "" | tostring | ascii_downcase) as $t | $t != "zip" and $t != "tar")
             then "T\t\(.name | clean)\t\(.dist.type // "(none)" | clean)"
           elif (host as $h | $ok | any(. == $h) | not) then "H\t\(.name | clean)\t\(host | clean)"
           else empty end ] | .[0]) as $bad
    | if $bad != null then $bad
      else "OK\t\([$p[] | select(.type != "metapackage") | "\(.name)@\(.version)"] | unique | length)" end' \
      "$PROJ_NEW_LOCK" 2> "$d/lock.err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    UNCHECKED_REASON="composer wrote a lockfile the check cannot read: $(hg_first_line "$d/lock.err" '.')"
    return 1
  fi
  _hgr_composer_lockline "$out" || return 1
  min="$_HGR_COMPOSER_MIN"
  case "$min" in ''|*[!0-9]*) UNCHECKED_REASON="composer wrote a lockfile the check cannot read"; return 1 ;; esac
  if [ "$min" -lt 1 ]; then
    UNCHECKED_REASON="composer wrote a lockfile without packages; there is no tree to check"
    return 1
  fi
  _HGR_COMPOSER_APNOTES=()
  if [ "$PROJ_MODE" = project ]; then
    _hgr_composer_apafter "$min" || return 1
  fi

  TREE_LOCKS=("$PROJ_NEW_LOCK")
  TREE_MIN=("$min")
  TREE_BASE=("$PROJ_BASE")
  TREE_BASE_SUM=("$PROJ_BASE_SUM")
  TREE_NAMES=("${_HGR_COMPOSER_NAMES[@]}")
  TREE_SKIP=()
  TREE_FOLD=lower
  TREE_NOTES=()
  TREE_WARNINGS=()
  TREE_TRUSTED=""
  if [ "${PROJ_MODE:-}" = project ]; then
    out="${PROJ_ROOT:-}"
    case "$out" in "$HOME") out="~" ;; "$HOME"/*) out="~${out#"$HOME"}" ;; esac
    TREE_WHERE="resolved in a throwaway copy of this project's composer.json and composer.lock${out:+ ($out)} — your project was not touched; $_HGR_COMPOSER_RUNS"
    [ -n "${PROJ_BASE:-}" ] || TREE_NOLOCK=composer.lock
    if [ "${PROJ_NOCHANGE:-}" = 1 ]; then
      TREE_NOTES=("this add changes nothing: $_HGR_COMPOSER_SPECS already in ${PROJ_LOCK_NAME:-composer.lock}; checked as the lockfile has it")
    fi
    if [ -n "$_HGR_COMPOSER_PIN" ]; then
      TREE_NOTES+=("Symfony packages limited to $_HGR_COMPOSER_PIN, as the Flex plugin does at install (extra.symfony.require)")
    fi
    TREE_NOTES+=(${_HGR_COMPOSER_APNOTES[@]+"${_HGR_COMPOSER_APNOTES[@]}"})
    # Trusted plugins that are installed or arrive: a warning each, and their
    # names for safe-add's comparison after the install.
    n=0
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      TREE_WARNINGS+=("plugin '$p' $_HGR_COMPOSER_TRUST_WARN (${_HG_TRUST_CFG:-$_HGR_COMPOSER_CFG}); $_HGR_COMPOSER_TRUST_RUNS")
      [ "$p" != php-http/discovery ] || TREE_WARNINGS+=("$_HGR_COMPOSER_TRUST_DISC")
      TREE_TRUSTED="${TREE_TRUSTED:+$TREE_TRUSTED, }'$p'"; n=$((n + 1))
    done <<EOF
$_HGR_COMPOSER_TRUSTED
EOF
    if [ "$n" -eq 1 ]; then TREE_TRUSTED="plugin $TREE_TRUSTED"
    elif [ "$n" -gt 1 ]; then TREE_TRUSTED="plugins $TREE_TRUSTED"; fi
    TREE_NOTES+=("$_HGR_COMPOSER_NOTE_AGAIN")
  else
    TREE_WHERE="no composer.json in this folder: resolved in an empty project — Composer picked the newest mutually compatible versions, as installing here would"
    TREE_NOTES=("$_HGR_COMPOSER_NOTE_AGAIN")
  fi
  return 0
}
