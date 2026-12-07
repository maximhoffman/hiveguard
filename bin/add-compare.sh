# shellcheck shell=bash
# bin/add-compare.sh — sourced by safe-add next to add-gate.sh and
# add-project.sh (design 16.11, owner decision (b) of 2026-12-03): after an
# install that followed a passed check, the lockfile the manager wrote in the
# project is read with the same reader as the checked one, and the two sets of
# registry packages (name, version) are compared.
#
# Covered lockfiles: package-lock.json, npm-shrinkwrap.json, pnpm-lock.yaml
# (version 6 and later), yarn.lock (Yarn 1 and Berry), bun.lock, uv.lock,
# composer.lock. Every file is only read (jq, awk); nothing in it is run or
# handed to a shell. Entries that do not come from a registry (workspace
# members, local folders, git, archive URLs, Yarn patches) cannot be scanned;
# they are compared by an identity (the best stable key the lockfile gives),
# so one the install brought is not hidden. The project itself is left out.
#
# Bash 3.2.

# _hg_cmp_kind <basename> — the reader for a lockfile name, or 1.
_hg_cmp_kind() {
  case "$1" in
    package-lock.json|npm-shrinkwrap.json) printf 'npm\n' ;;
    pnpm-lock.yaml) printf 'pnpm\n' ;;
    yarn.lock) printf 'yarn\n' ;;
    bun.lock) printf 'bun\n' ;;
    uv.lock) printf 'uv\n' ;;
    composer.lock) printf 'composer\n' ;;
    *) return 1 ;;
  esac
}

# _hg_cmp_fold <kind> — how names are compared, as the check folds them
# (the gate's TREE_FOLD): node exact, Composer lower case, uv pep503.
_hg_cmp_fold() {
  case "$1" in
    uv) printf 'pep503\n' ;;
    composer) printf 'lower\n' ;;
    *) printf 'exact\n' ;;
  esac
}

# _hg_cmp_raw <kind> <file> — one line per entry: `P<TAB>name<TAB>version`
# for a registry package, `S<TAB>identity` for an entry left out (not from a
# registry): npm the packages key, `resolved` and version; pnpm the full key;
# Yarn 1 the first spec, `resolved` and version; Berry the resolution; bun the
# first array word; uv name, source kind and value; Composer the name, version,
# archive or source type and reference.
# Non-zero with a reason on stderr when the file is not in the expected form.
_hg_cmp_raw() {
  local k="$1" f="$2" h
  case "$k" in
    npm)
      # Link entries point at a folder entry, which is the one counted. A
      # folder entry (a key without node_modules/: workspace member, file:
      # dependency) and an entry whose `resolved` is not a registry archive
      # (git, file, or an http(s) URL without the registry's /-/<file>.tgz
      # shape) are left out.
      jq -r '
        if type != "object" then error("not a JSON object") else . end
        | if (.packages | type) != "object"
          then error("it has no packages section (lockfile version 1 is not read)") else . end
        | .packages | to_entries[] | select(.key != "")
        | .key as $k | .value as $v
        | if ($v | type) != "object" then error("an entry is not an object")
          elif ($v.link // false) == true then empty
          elif ($k | test("(^|/)node_modules/") | not)
            or (($v.resolved // "https://") | tostring | test("^https?://") | not)
            or (($v.resolved // "https://r/-/x.tgz") | tostring | test("/-/[^/?#]+\\.tgz([?#].*)?$") | not)
            or (($v.version // "") | tostring | test("^[0-9]") | not)
          then "S\t" + ([$k, ($v.resolved // "" | tostring), ($v.version // "" | tostring)]
                        | map(select(. != "")) | join(" "))
          else "P\t\(($v.name // ($k | split("node_modules/") | last)) | tostring)\t\($v.version | tostring)" end' \
        "$f" ;;
    pnpm)
      # The keys of `packages:` (version 9: name@version; version 6: a
      # leading / and the peer suffix in brackets, which is dropped). A key
      # whose version does not start with a digit (file:, link:, a git or
      # archive URL) is left out.
      LC_ALL=C awk -v q="'" '
        function unq(s) {
          if ((substr(s, 1, 1) == q || substr(s, 1, 1) == "\"") && substr(s, length(s), 1) == substr(s, 1, 1))
            s = substr(s, 2, length(s) - 2)
          return s
        }
        /^lockfileVersion:/ {
          v = $0; sub(/^lockfileVersion:[ \t]*/, "", v); v = unq(v)
          if (v !~ /^[0-9]+(\.[0-9]+)?$/ || v + 0 < 6) { why = "pnpm lockfile version " v " is not read"; exit }
          hv = 1; next
        }
        /^packages:[ \t]*$/ { p = 1; seen = 1; next }
        p && /^[^ \t#]/ { p = 0 }
        p && /^  [^ \t#]/ {
          k = $0; sub(/^  /, "", k)
          if (k !~ /:$/ && k !~ /: \{\}$/) { why = "a key of its packages section is not in the expected form"; exit }
          sub(/: \{\}$/, "", k); sub(/:$/, "", k); k = unq(k); sub(/^\//, "", k)
          full = k
          i = index(k, "("); if (i > 0) k = substr(k, 1, i - 1)
          at = 0
          for (j = length(k); j > 1; j--) if (substr(k, j, 1) == "@") { at = j; break }
          if (at == 0) { print "S\t" full; next }
          ver = substr(k, at + 1)
          if (ver ~ /^[0-9]/) print "P\t" substr(k, 1, at - 1) "\t" ver; else print "S\t" full
        }
        END {
          if (why == "" && !hv) why = "it has no lockfileVersion line"
          if (why == "" && !seen) why = "it has no packages section"
          if (why != "") { print why > "/dev/stderr"; exit 1 }
        }' "$f" ;;
    yarn)
      h="$(LC_ALL=C grep -m 1 -E -x '# yarn lockfile v1|__metadata:' "$f" 2>/dev/null)" || h=""
      case "$h" in
        '# yarn lockfile v1')
          # The first spec of each head names the package (an npm: alias names
          # the real package after npm:); a registry entry has a version and an
          # http(s) archive under /-/. file:, link: and git entries are left out.
          LC_ALL=C awk '
            function done(  s, i, at, j, n, id) {
              if (!inb) return
              inb = 0
              s = h; sub(/:$/, "", s)
              i = index(s, ", "); if (i > 0) s = substr(s, 1, i - 1)
              gsub(/"/, "", s)
              id = s; if (res != "") id = id " " res; if (ver != "") id = id " " ver
              i = index(s, "@npm:"); if (i > 1) s = substr(s, i + 5)
              at = 0
              for (j = length(s); j > 1; j--) if (substr(s, j, 1) == "@") { at = j; break }
              if (at == 0) { print "S\t" id; return }
              n = substr(s, 1, at - 1)
              if (res ~ /^https?:\/\// && index(res, "/-/") > 0 && ver ~ /^[0-9]/) print "P\t" n "\t" ver
              else print "S\t" id
            }
            /^[^ \t#]/ { done(); if ($0 ~ /:$/) { inb = 1; h = $0; ver = ""; res = "" }; next }
            inb && /^  version / { ver = $2; gsub(/"/, "", ver); next }
            inb && /^  resolved / { res = $2; gsub(/"/, "", res); next }
            END { done() }' "$f" ;;
        __metadata:)
          # Berry: the `resolution:` of each entry; `name@npm:version` is a
          # registry package. The project itself (@workspace:.) is left out
          # without a count; other workspaces, patch:, file:, link:, portal:
          # and git resolutions are left out and counted.
          LC_ALL=C awk '
            /^[^ \t#]/ { inb = ($0 !~ /^__metadata:/); next }
            inb && /^  resolution: / {
              r = $0; sub(/^  resolution:[ \t]*/, "", r); gsub(/"/, "", r)
              if (r ~ /@workspace:\.$/) next
              i = index(substr(r, 2), "@npm:")
              if (i > 0) {
                n = substr(r, 1, i); v = substr(r, i + 6)
                if (n !~ /@/ || n ~ /^@[^@]+$/) { if (v ~ /^[0-9]/) { print "P\t" n "\t" v; next } }
              }
              print "S\t" r
            }' "$f" ;;
        *) printf 'it is neither a Yarn 1 nor a Yarn Berry lockfile\n' >&2; return 1 ;;
      esac ;;
    bun)
      # The entries of "packages": the first word of each array is
      # name@version; workspace:, file:, link:, github: and git entries are
      # left out. Any other line inside the section makes the file unreadable.
      LC_ALL=C awk '
        /^  "packages": \{/ { p = 1; seen = 1; next }
        p && /^  \}/ { p = 0; next }
        p && /^[ \t]*$/ { next }
        p {
          if (!match($0, /^    "[^"]*": \["[^"]*"/)) { why = "an entry of its packages section is not in the expected form"; exit }
          s = substr($0, RSTART, RLENGTH); sub(/^    "[^"]*": \["/, "", s); sub(/"$/, "", s)
          at = 0
          for (j = length(s); j > 1; j--) if (substr(s, j, 1) == "@") { at = j; break }
          if (at == 0) { print "S\t" s; next }
          v = substr(s, at + 1)
          if (v ~ /^[0-9]/) print "P\t" substr(s, 1, at - 1) "\t" v; else print "S\t" s
        }
        END {
          if (why == "" && !seen) why = "it has no packages section"
          if (why != "") { print why > "/dev/stderr"; exit 1 }
        }' "$f" ;;
    uv)
      # Every [[package]] block: from an http(s) registry → name and
      # version (a forked lock gives one line per version); the project
      # itself (editable or virtual ".") left out without a count; anything
      # else (workspace members, path, directory, git, url, a local
      # registry) left out and counted. Every entry with one version also
      # gives a `V<TAB>name<TAB>version` line (hg_cmp_read keeps those
      # apart, for the shell guard's check of every name). The top-level
      # `version = N` line is required: without it the file is not a
      # uv.lock. TOML's freedom is read where it does not change the
      # meaning (indentation, a comment or spaces in a table header, an
      # inline `package = [ … ]`). The rest is an ALLOWLIST: only the table
      # headers uv writes ([[package]], [package.*], [[package.*]],
      # [manifest*], [options*]) and its top-level keys are read; any other
      # header or top-level key, a quoted or escaped header or key, or a
      # multi-line string makes the file unreadable, never skipped.
      LC_ALL=C awk '
        BEGIN { Q = sprintf("%c", 39) }
        function fail(m) { if (why == "") why = m }
        function done() {
          if (!inb) return
          inb = 0
          if (name == "" || nsrc != 1) { fail("a package entry has no name or not one source"); return }
          if (kind == "registry" && val ~ /^https?:\/\/[^\/]/) {
            if (nver != 1 || ver == "") { fail("a registry package has no version"); return }
            print "P\t" name "\t" ver; return
          }
          if (nver == 1 && ver != "") print "V\t" name "\t" ver
          if ((kind == "editable" || kind == "virtual") && val == ".") return
          print "S\t" name " " kind " " val
        }
        function opn() { done(); tbl = 1; inb = 1; sb = 0; name = ""; ver = ""; nver = 0; nsrc = 0; kind = ""; val = "" }
        # strip(s): s without a comment, string-aware; DEPTH counts the
        # brackets and braces left open (inline package list only)
        function strip(s,   i, n, c, q, out) {
          n = length(s); q = ""; out = ""
          for (i = 1; i <= n; i++) {
            c = substr(s, i, 1)
            if (q != "") {
              if (q == "\"" && c == "\\") { out = out c substr(s, i + 1, 1); i++; continue }
              if (c == q) q = ""
            } else if (c == "\"" || c == "\047") q = c
            else if (c == "#") break
            else if (c == "[" || c == "{") DEPTH++
            else if (c == "]" || c == "}") DEPTH--
            out = out c
          }
          if (q != "") fail("a string is not closed on its line")
          return out
        }
        # opens(s): DEPTH += the brackets s leaves open, as strip counts them;
        # without a literal string or an escape (the lines uv writes), by
        # regex instead of a character loop (5x faster on a large lock)
        function opens(s,   u) {
          if (index(s, Q) || index(s, "\\")) { strip(s); return }
          u = s; gsub(/"[^"]*"/, "", u)
          if (index(u, "\"")) { fail("a string is not closed on its line"); return }
          sub(/#.*/, "", u)
          DEPTH += gsub(/[[{]/, "", u); DEPTH -= gsub(/[]}]/, "", u)
        }
        function tokz(s,   i, j, n, c, w, q) {
          NT = 0; split("", T); n = length(s); i = 1
          while (i <= n && why == "") {
            c = substr(s, i, 1)
            if (c == " " || c == "\t" || c == "\n" || c == "\r") { i++; continue }
            if (index("[]{},=", c)) { T[++NT] = c; i++; continue }
            if (c == "\"" || c == "\047") {
              q = c; w = ""; j = i + 1
              while (j <= n) {
                c = substr(s, j, 1)
                if (q == "\"" && c == "\\") { w = w c substr(s, j + 1, 1); j += 2; continue }
                if (c == q || c == "\n") break
                w = w c; j++
              }
              if (j > n || substr(s, j, 1) != q) { fail("a string in the inline package list is not closed"); return }
              T[++NT] = "S:" w; i = j + 1; continue
            }
            if (c ~ /[A-Za-z0-9_+.:-]/) {
              j = i; while (j <= n && substr(s, j, 1) ~ /[A-Za-z0-9_+.:-]/) j++
              T[++NT] = "B:" substr(s, i, j - i); i = j; continue
            }
            fail("an unexpected character in the inline package list"); return
          }
        }
        function skipv(p,   d) {
          if (T[p] != "[" && T[p] != "{") return p + 1
          d = 0
          do { if (T[p] == "[" || T[p] == "{") d++; else if (T[p] == "]" || T[p] == "}") d--; p++ } while (d > 0 && p <= NT)
          return p
        }
        function inline(s,   p, k, dot) {
          tokz(s)
          if (why != "") return
          p = 1
          if (T[p] != "[") { fail("the inline package list is not a list"); return }
          p++
          while (why == "") {
            if (T[p] == "]") { p++; break }
            if (T[p] != "{") { fail("an entry of the inline package list is not a table"); return }
            p++; opn()
            while (why == "") {
              if (T[p] == "}") { p++; break }
              if (T[p] !~ /^[SB]:/) { fail("an inline package entry has a key not in the expected form"); return }
              k = substr(T[p], 3); dot = (substr(T[p], 1, 1) == "B" && index(k, ".")) || T[p + 1] ~ /^B:\./
              p++
              while (T[p] ~ /^B:\./) p++
              if (T[p] != "=") { fail("an inline package entry is not in the expected form"); return }
              p++
              if (dot) { if (k ~ /^(name|version|source)(\.|$)/) { fail("an inline package entry has a dotted key"); return }; p = skipv(p) }
              else if (k == "name") {
                if (T[p] ~ /^S:[A-Za-z0-9._-]+$/) name = substr(T[p], 3); else { fail("a package name is not in the expected form"); return }
                p++
              } else if (k == "version") {
                nver++
                if (T[p] ~ /^S:[A-Za-z0-9.+!_-]+$/) ver = substr(T[p], 3); else { fail("a version is not in the expected form"); return }
                p++
              } else if (k == "source") {
                nsrc++
                if (T[p] == "{" && T[p + 1] ~ /^B:[a-z][a-z-]*$/ && T[p + 2] == "=" && T[p + 3] ~ /^S:/ && T[p + 4] == "}") {
                  kind = substr(T[p + 1], 3); val = substr(T[p + 3], 3); p += 5
                } else { fail("a source is not in the expected form"); return }
              } else p = skipv(p)
              if (T[p] == ",") { p++; continue }
              if (T[p] == "}") { p++; break }
              fail("an inline package entry is not in the expected form"); return
            }
            if (why != "") return
            done()
            if (T[p] == ",") { p++; continue }
            if (T[p] == "]") { p++; break }
            fail("the inline package list is not in the expected form"); return
          }
          if (why == "" && p <= NT) fail("text after the inline package list")
        }
        # A multi-line string anywhere: uv never writes one, and its text could
        # be read here as keys and headers.
        index($0, "\"\"\"") || index($0, Q Q Q) { fail("it holds a multi-line string, which uv does not write"); next }
        inl {
          buf = buf "\n" strip($0)
          if (DEPTH <= 0) { inl = 0; inline(buf) }
          next
        }
        # the continuation lines of a multi-line value (resolution-markers,
        # wheels, dependencies, …): part of the key above, never keys
        cont { DEPTH = 0; opens($0); cdepth += DEPTH; if (cdepth <= 0) cont = 0; next }
        { t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t) }
        t == "" || substr(t, 1, 1) == "#" { next }
        t ~ /^\[/ {
          h = t
          if (match(h, /\][ \t]*#/)) h = substr(h, 1, RSTART)
          if (index(h, "\\") || index(h, "\"") || index(h, Q)) { fail("a table header is quoted or escaped, which uv does not write"); next }
          gsub(/[ \t]+/, "", h)
          tbl = 1
          if (h == "[[package]]") opn()
          else if (h ~ /^\[package(\.[A-Za-z0-9_-]+)+\]$/ || h ~ /^\[\[package(\.[A-Za-z0-9_-]+)+\]\]$/) sb = 1
          else if (h ~ /^\[(manifest|options)(\.[A-Za-z0-9_-]+)*\]$/ || h ~ /^\[\[(manifest|options)(\.[A-Za-z0-9_-]+)+\]\]$/) done()
          else fail("a table header uv does not write")
          next
        }
        # a key line: a bare, possibly dotted key; anything else is refused
        t !~ /^[A-Za-z0-9_-]+([ \t]*\.[ \t]*[A-Za-z0-9_-]+)*[ \t]*=/ { fail("a line that is not a key uv writes"); next }
        {
          k = substr(t, 1, index(t, "=") - 1); gsub(/[ \t]+/, "", k)
          if (!(tbl == 0 && k == "package")) {
            DEPTH = 0; opens(substr(t, index(t, "=") + 1))
            if (DEPTH > 0) { cont = 1; cdepth = DEPTH }
          }
        }
        !tbl {
          if (k !~ /^(version|revision|requires-python|resolution-markers|supported-markers|required-markers|conflicts|package)$/) { fail("a top-level key uv does not write"); next }
          if (k == "version") { if (t ~ /^version = [0-9]+$/) hv = 1; else fail("the lockfile version line is not in the expected form"); next }
          if (k == "package") {
            if (t ~ /^package[ \t]*=[ \t]*\[/) {
              s = t; sub(/^package[ \t]*=[ \t]*/, "", s)
              DEPTH = 0; buf = strip(s)
              if (DEPTH <= 0) inline(buf); else inl = 1
            } else fail("a top-level key naming package is not in the expected form")
          }
          next
        }
        inb && !sb && k ~ /^(name|version|source)\./ { fail("a package entry has a dotted key"); next }
        inb && !sb && t ~ /^name[ \t]*=/ {
          if (t ~ /^name = "[A-Za-z0-9._-]+"$/) { name = t; sub(/^name = "/, "", name); sub(/"$/, "", name) }
          else fail("a package name is not in the expected form")
          next
        }
        inb && !sb && t ~ /^version[ \t]*=/ {
          nver++
          if (t ~ /^version = "[A-Za-z0-9.+!_-]+"$/) { ver = t; sub(/^version = "/, "", ver); sub(/"$/, "", ver) }
          else fail("a version is not in the expected form")
          next
        }
        inb && !sb && t ~ /^source[ \t]*=/ {
          nsrc++
          if (t ~ /^source = \{ [a-z][a-z-]* = "[^"]*" \}$/) {
            kind = t; sub(/^source = \{ /, "", kind); sub(/ = ".*$/, "", kind)
            val = t; sub(/^source = \{ [a-z][a-z-]* = "/, "", val); sub(/" \}$/, "", val)
          } else fail("a source line is not in the expected form")
          next
        }
        END {
          if (inl) fail("the inline package list is not closed")
          if (cont) fail("a list or table is not closed")
          done()
          if (why == "" && !hv) why = "it has no lockfile version line"
          if (why != "") { print why > "/dev/stderr"; exit 1 }
        }' "$f" ;;
    composer)
      # packages and packages-dev. A metapackage installs no code and is not
      # counted by the check either: left out without a count. A dev- or
      # -dev version (a branch) and anything not in a zip or tar archive
      # (path repositories) are left out and counted.
      jq -r '
        def list($k): (.[$k] // []) | if type == "array" then . else error("\($k) is not a list") end;
        if type != "object" then error("not a JSON object") else . end
        | if has("packages") then . else error("it has no packages list") end
        | (list("packages") + list("packages-dev"))[]
        | if type != "object" or (.name | type) != "string" or (.version | type) != "string"
          then error("an entry without a name or a version")
          elif .type == "metapackage" then empty
          elif (.version | ascii_downcase | test("^dev-|-dev$"))
            or (((.dist.type // "") | tostring | ascii_downcase) as $t | ($t != "zip" and $t != "tar"))
          then "S\t" + ([(.name | ascii_downcase), .version,
                         ((.dist.type // .source.type // "") | tostring),
                         ((.dist.reference // .source.reference // "") | tostring)]
                        | map(select(. != "")) | join(" "))
          else "P\t\(.name)\t\(.version)" end' "$f" ;;
    *) printf 'no reader for it\n' >&2; return 1 ;;
  esac
}

# hg_cmp_read <lockfile> <lockfile name> <out> — the registry packages of a
# lockfile as sorted, distinct `name<TAB>version` lines in <out> (names folded
# as the check folds them), and the identities of the entries left out as
# sorted, distinct lines in <out>.skip (for uv.lock, the name and version of
# each left-out entry that has one go to <out>.vers as `name<TAB>version`,
# names folded; the comparison itself does not use them). Sets HG_CMP_SKIP (lines in <out>.skip)
# and HG_CMP_COUNT (lines in <out>). 1 with HG_CMP_WHY when the file is missing,
# not a regular file, not a covered lockfile, not in the expected form, or
# holds a name or version outside a short safe set of characters.
hg_cmp_read() {
  local f="$1" b="$2" out="$3" k fold s n
  HG_CMP_SKIP=0; HG_CMP_COUNT=0; HG_CMP_WHY=""
  k="$(_hg_cmp_kind "$b")" || { HG_CMP_WHY="$b is not a lockfile this comparison reads"; return 1; }
  if [ ! -e "$f" ] && [ ! -L "$f" ]; then HG_CMP_WHY="there is no $b"; return 1; fi
  [ -f "$f" ] || { HG_CMP_WHY="$b is not a regular file"; return 1; }
  [ -s "$f" ] || { HG_CMP_WHY="$b is empty"; return 1; }
  hg_need jq || { HG_CMP_WHY="jq is not installed"; return 1; }
  fold="$(_hg_cmp_fold "$k")"
  rm -f "$out" "$out.raw" "$out.err" "$out.all" "$out.skip" "$out.sall" "$out.vers" \
    || { HG_CMP_WHY="internal: the comparison could not write its files"; return 1; }
  if ! _hg_cmp_raw "$k" "$f" > "$out.raw" 2> "$out.err"; then
    HG_CMP_WHY="$b could not be read: $(hg_first_line "$out.err" '.')"
    HG_CMP_WHY="${HG_CMP_WHY%: }"
    return 1
  fi
  # A left-out entry's identity (`S<TAB>identity`) is only compared and
  # printed: control characters become ?, and it is cut at 200 characters.
  LC_ALL=C awk -F '\t' -v fold="$fold" -v out="$out.all" -v sk="$out.sall" -v vs="$out.vers" '
        BEGIN { printf "" > sk; printf "" > vs }
        $1 == "V" {
          # the name and version of an entry left out (uv.lock): kept apart in
          # <out>.vers, only when both are in the safe set
          if (NF == 3 && $2 ~ /^[A-Za-z0-9@\/._~-]+$/ && $3 ~ /^[A-Za-z0-9._+!~-]+$/) {
            n = $2
            if (fold != "exact") { n = tolower(n); if (fold == "pep503") gsub(/[-_.]+/, "-", n) }
            print n "\t" $3 > vs
          }
          next
        }
        substr($0, 1, 1) == "S" && (length($0) == 1 || substr($0, 2, 1) == "\t") {
          id = substr($0, 3)
          gsub(/[\001-\037\177]/, "?", id)
          if (id == "") id = "?"
          if (length(id) > 200) id = substr(id, 1, 200) "..."
          print id > sk; next
        }
        $1 == "P" && NF == 3 && $2 ~ /^[A-Za-z0-9@\/._~-]+$/ && $3 ~ /^[A-Za-z0-9._+!~-]+$/ {
          n = $2
          if (fold != "exact") { n = tolower(n); if (fold == "pep503") gsub(/[-_.]+/, "-", n) }
          print n "\t" $3 > out; next
        }
        { bad = 1; exit }
        END { if (bad) exit 1 }' "$out.raw" || {
    HG_CMP_WHY="$b holds an entry this comparison cannot read"; return 1; }
  [ -f "$out.all" ] || : > "$out.all"
  LC_ALL=C sort -u "$out.all" > "$out" && LC_ALL=C sort -u "$out.sall" > "$out.skip" \
    || { HG_CMP_WHY="internal: the comparison could not sort its list"; return 1; }
  s="$(wc -l < "$out.skip" | tr -d ' ')"
  n="$(wc -l < "$out" | tr -d ' ')"
  case "$s" in ''|*[!0-9]*) HG_CMP_WHY="internal: the comparison lost its count"; return 1 ;; esac
  case "$n" in ''|*[!0-9]*) HG_CMP_WHY="internal: the comparison lost its count"; return 1 ;; esac
  HG_CMP_SKIP="$s"; HG_CMP_COUNT="$n"
  rm -f "$out.raw" "$out.err" "$out.all" "$out.sall"
  return 0
}

# hg_cmp_diff <checked> <installed> <extra> <missing> — two sorted lists from
# hg_cmp_read → the pairs only in the installed list (<extra>) and only in the
# checked list (<missing>), as `name<TAB>version`. Sets HG_CMP_NEXTRA and
# HG_CMP_NMISSING.
hg_cmp_diff() {
  local c="$1" i="$2" e="$3" m="$4" r
  HG_CMP_NEXTRA=""; HG_CMP_NMISSING=""
  r="$(LC_ALL=C awk -v e="$e" -v m="$m" '
        BEGIN { printf "" > e; printf "" > m }
        FILENAME == ARGV[1] { if ($0 != "") ck[$0] = 1; next }
        $0 != "" { ins[$0] = 1; if (!($0 in ck)) { print > e; ne++ } }
        END {
          for (k in ck) if (!(k in ins)) { print k > m; nm++ }
          printf "%d %d\n", ne, nm
        }' "$c" "$i")" || return 1
  LC_ALL=C sort "$e" -o "$e" && LC_ALL=C sort "$m" -o "$m" || return 1
  read -r HG_CMP_NEXTRA HG_CMP_NMISSING <<<"$r" || return 1
  case "$HG_CMP_NEXTRA$HG_CMP_NMISSING" in ''|*[!0-9]*) return 1 ;; esac
  return 0
}

# hg_cmp_tree <lockfile name> <extra> <dir> — the hand-over to the gate for
# the extra pairs: a lockfile the scanner reads, in the ecosystem of the
# manager (an npm package-lock for node, a requirements list for uv, a
# composer.lock for Composer). A name with several new versions is spread over
# several files (one version per name per file). Sets TREE_* as a resolver
# would; 1 when the files could not be written.
hg_cmp_tree() {
  local b="$1" x="$2" d="$3" k r f nm
  k="$(_hg_cmp_kind "$b")" || return 1
  rm -rf "$d" && mkdir -p "$d" || return 1
  LC_ALL=C awk -F '\t' -v d="$d" 'NF == 2 { r = ++seen[$1]; print > (d "/r" r ".pairs") }' "$x" || return 1
  TREE_LOCKS=(); TREE_MIN=(); TREE_BASE=(); TREE_BASE_SUM=(); TREE_NAMES=(); TREE_SKIP=()
  r=1
  while [ -f "$d/r$r.pairs" ]; do
    mkdir -p "$d/r$r" || return 1
    case "$k" in
      npm|pnpm|yarn|bun)
        f="$d/r$r/package-lock.json"
        jq -R -n '[ inputs | split("\t") | { key: ("node_modules/" + .[0]), value: { name: .[0], version: .[1] } } ]
                  | from_entries
                  | { name: "hiveguard-compare", lockfileVersion: 3, requires: true,
                      packages: ({ "": { name: "hiveguard-compare" } } + .) }' "$d/r$r.pairs" > "$f" || return 1 ;;
      uv)
        f="$d/r$r/requirements.txt"
        LC_ALL=C awk -F '\t' '{ print $1 "==" $2 }' "$d/r$r.pairs" > "$f" || return 1 ;;
      composer)
        f="$d/r$r/composer.lock"
        jq -R -n '{ packages: [ inputs | split("\t") | { name: .[0], version: .[1] } ], "packages-dev": [] }' \
          "$d/r$r.pairs" > "$f" || return 1 ;;
      *) return 1 ;;
    esac
    TREE_LOCKS+=("$f")
    TREE_MIN+=("$(wc -l < "$d/r$r.pairs" | tr -d ' ')")
    TREE_BASE+=(""); TREE_BASE_SUM+=("")
    r=$((r + 1))
  done
  [ "${#TREE_LOCKS[@]}" -ge 1 ] || return 1
  while IFS= read -r nm; do
    [ -n "$nm" ] && TREE_NAMES+=("$nm")
  done < <(LC_ALL=C cut -f 1 "$x" | LC_ALL=C sort -u)
  case "$k" in
    uv) TREE_FOLD=pep503 ;;
    composer) TREE_FOLD=lower ;;
    *) TREE_FOLD=exact; TREE_SKIP=(hiveguard-compare) ;;
  esac
  return 0
}
