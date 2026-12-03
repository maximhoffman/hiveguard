"""REFERENCE IMPLEMENTATION — dependency origin for the daily report.

Design: docs/superpowers/specs/2026-11-29-report-dependency-origin-design.md
Plan:   docs/superpowers/plans/2026-11-29-report-dependency-origin-plan.md

Not shipped and not imported by anything. Tasks T1 (part 1) and T2 (part 2)
transfer these functions into report_python in bin/osv-daily; the plan says
exactly where. Part 1 was run during design against the three fixtures in
tests/fixtures/origin/ and 28 edge cases; part 2 against 14 sample origins.

  python3 <this file> uv  tests/fixtures/origin/uv-simple.lock.toml
  python3 <this file> npm tests/fixtures/origin/npm-workspace.lock.json
  python3 <this file> demo          # the markup of part 2 for sample origins
"""
import html

# ============================ PART 1 — scan side (T1) ========================
# --- dependency origin (render.packages[].origin) ----------------------------
# How a vulnerable package got into the project, read from the lockfile itself
# (the scanner's JSON carries no dependency graph). Covered: uv.lock and
# package-lock.json (lockfileVersion 2/3). Anything else, an unreadable or
# unexpected lockfile, or a package the graph does not contain → None: the row
# then renders exactly as before. Never raises.
import json, os, re, sys, fnmatch
try:
    import tomllib                      # python >= 3.11; without it uv.lock has no origin
except Exception:
    tomllib = None

ORIGIN_MAX_BYTES = 64 * 1024 * 1024     # a lockfile larger than this is not parsed
ORIGIN_MAX_CHAINS = 3                   # chains stored per package
ORIGIN_MAX_LEN = 20                     # a longer chain is counted in "more", not stored
LOCAL_SOURCES = ("editable", "virtual", "directory", "path", "workspace")
OTHER_SOURCES = ("git", "url")

def _where(w, kind=""):
    # shown in the report and saved in the state: no credentials, bounded. The
    # userinfo goes up to the LAST "@" of the authority; a git / url source also
    # loses its query string (tokens travel there) but keeps a "#" ref / commit.
    base, hsh, frag = w.partition("#")
    if kind in OTHER_SOURCES:
        base = base.split("?", 1)[0]
    base = re.sub(r'^([^/]*//)[^/?]*@', r'\1', base, count=1)
    return (base + hsh + frag)[:200]

def _pep503(n):
    return re.sub(r'[-_.]+', '-', (n or "").lower())

# A lock graph: nodes = {key: {"name", "version", "source", "where"}} (source ""
# = the registry), edges = {key: [key, …]}, roots = [key, …] (the project itself
# and its workspace members), norm = the name normaliser of the ecosystem.

def _uv_graph(path):
    if tomllib is None:
        return None
    with open(path, "rb") as f:
        doc = tomllib.load(f)
    pkgs = [p for p in (doc.get("package") or []) if isinstance(p, dict) and isinstance(p.get("name"), str)]
    nodes, by_name, raw = {}, {}, {}
    for p in pkgs:
        name = _pep503(p["name"])
        ver = p.get("version") if isinstance(p.get("version"), str) else ""
        key = (name, ver)
        src = p.get("source") if isinstance(p.get("source"), dict) else {}
        kind, where = "", ""
        for k in ("editable", "virtual", "directory", "path", "git", "url"):
            if isinstance(src.get(k), str):
                kind, where = k, src[k]
                break
        if not kind and not isinstance(src.get("registry"), str):
            kind = "unknown"            # a source this code does not know: no label, no note
        if key in nodes:
            # the same name and version listed twice: the dependencies of both
            # count, and two different sources → no claim (in any order)
            raw[key].append(p)
            if (nodes[key]["source"], nodes[key]["where"]) != (kind, _where(where, kind)):
                nodes[key]["source"], nodes[key]["where"] = "unknown", ""
            continue
        nodes[key] = {"name": p["name"], "version": ver, "source": kind, "where": _where(where, kind)}
        by_name.setdefault(name, []).append(key)
        raw[key] = [p]
    members = (doc.get("manifest") or {}).get("members") if isinstance(doc.get("manifest"), dict) else None
    member_names = {_pep503(m) for m in members if isinstance(m, str)} if isinstance(members, list) else set()
    roots = sorted(k for k, n in nodes.items()
                   if (k[0] in member_names and n["source"] in ("editable", "virtual"))
                   or (n["source"] in ("editable", "virtual") and n["where"] == "."))
    def targets(dep):
        if not isinstance(dep, dict) or not isinstance(dep.get("name"), str):
            return []
        cands = by_name.get(_pep503(dep["name"]), [])
        if isinstance(dep.get("version"), str):
            cands = [k for k in cands if k[1] == dep["version"]]
        return cands
    def dep_list(v):
        return v if isinstance(v, list) else []
    # extras switched on per node: every extra and group of a root; for the rest,
    # the extras named on an incoming edge (fixpoint)
    extras = {k: set() for k in nodes}
    root_set = set(roots)
    for k in roots:
        for p in raw[k]:
            od = p.get("optional-dependencies")
            if isinstance(od, dict):
                extras[k].update(od.keys())
    edges = {k: [] for k in nodes}
    def out_deps(k):
        deps = []
        for p in raw[k]:
            deps.extend(dep_list(p.get("dependencies")))
            od = p.get("optional-dependencies") if isinstance(p.get("optional-dependencies"), dict) else {}
            for e in sorted(extras[k]):
                deps.extend(dep_list(od.get(e)))
            if k in root_set:
                dd = p.get("dev-dependencies") if isinstance(p.get("dev-dependencies"), dict) else {}
                for g in sorted(dd):
                    deps.extend(dep_list(dd[g]))
        return deps
    queue, seen = list(roots), set(roots)
    if not roots:                       # no root found: edges only (source labels still work)
        queue, seen = sorted(nodes), set(nodes)
    while queue:
        k = queue.pop(0)
        outs = []
        for dep in out_deps(k):
            want = dep.get("extra") if isinstance(dep, dict) and isinstance(dep.get("extra"), list) else []
            for t in targets(dep):
                if t not in outs:
                    outs.append(t)
                grew = False
                for e in want:
                    if isinstance(e, str) and e not in extras[t]:
                        extras[t].add(e); grew = True
                if t not in seen or grew:
                    seen.add(t)
                    if t not in queue:
                        queue.append(t)
        edges[k] = outs
    return {"nodes": nodes, "edges": edges, "roots": roots, "norm": _pep503}

def _npm_name(key, ent):
    if isinstance(ent.get("name"), str) and ent["name"]:
        return ent["name"]
    i = key.rfind("node_modules/")
    return key[i + len("node_modules/"):] if i != -1 else ""

def _npm_graph(path):
    with open(path, "rb") as f:
        doc = json.load(f)
    pk = doc.get("packages") if isinstance(doc, dict) else None
    if not isinstance(pk, dict) or "" not in pk:
        return None                     # lockfileVersion 1 (no "packages" map): not covered
    ents = {k: v for k, v in pk.items() if isinstance(k, str) and isinstance(v, dict)}
    def follow(k):                      # a link entry stands for the entry it points at
        e = ents.get(k)
        if e is not None and e.get("link") is True and isinstance(e.get("resolved"), str) \
           and e["resolved"] in ents and ents[e["resolved"]].get("link") is not True:
            return e["resolved"]
        return k
    link_name = {}                      # folder entry → the name it is linked under
    for k in sorted(ents):
        if ents[k].get("link") is True and follow(k) != k:
            link_name.setdefault(follow(k), _npm_name(k, {}))
    ws = ents[""].get("workspaces")
    if isinstance(ws, dict):
        ws = ws.get("packages")
    pats = [w[2:] if w.startswith("./") else w for w in ws if isinstance(w, str)] if isinstance(ws, list) else []
    nodes, roots = {}, [""]
    for k, e in ents.items():
        if e.get("link") is True:
            continue
        kind, where = "", ""
        res = e.get("resolved") if isinstance(e.get("resolved"), str) else ""
        name = _npm_name(k, e)
        if k == "":
            kind, where = "virtual", "."
        elif "node_modules/" not in k:   # a folder of the repo: workspace member or file: dependency
            member = any(fnmatch.fnmatchcase(k, p.rstrip("/")) for p in pats)
            kind, where = ("workspace" if member else "directory"), k
            name = name or link_name.get(k) or os.path.basename(k)
            if member:
                roots.append(k)         # workspace members are roots too
        elif res.startswith(("git+", "git:", "github:")):
            kind, where = "git", res
        elif res.startswith("file:"):
            kind, where = "path", res[5:]
        nodes[k] = {"name": name, "version": e.get("version") if isinstance(e.get("version"), str) else "",
                    "source": kind, "where": _where(where, kind)}
    roots = [""] + sorted(roots[1:])
    def resolve(frm, dep):              # node's nearest node_modules/<dep>, walking up
        parts = frm.split("/") if frm else []
        for i in range(len(parts), -1, -1):
            cand = "/".join(parts[:i] + ["node_modules", dep])
            if cand in ents:
                return follow(cand)
        return None
    edges = {}
    for k in nodes:
        e, outs = ents[k], []
        fields = ["dependencies", "optionalDependencies", "peerDependencies"]
        if k in roots:
            fields.append("devDependencies")
        for fld in fields:
            d = e.get(fld)
            for dep in sorted(d) if isinstance(d, dict) else []:
                t = resolve(k, dep)
                if t is not None and t in nodes and t not in outs:
                    outs.append(t)
        edges[k] = outs
    return {"nodes": nodes, "edges": edges, "roots": roots, "norm": lambda n: (n or "").lower()}

LOCK_GRAPHS = {"uv.lock": _uv_graph, "package-lock.json": _npm_graph, "npm-shrinkwrap.json": _npm_graph}
_graph_cache = {}

def lock_graph(src):
    if src not in _graph_cache:
        g = None
        fn = LOCK_GRAPHS.get(os.path.basename(src))
        try:
            if fn is not None and os.path.getsize(src) <= ORIGIN_MAX_BYTES:
                g = fn(src)
        except Exception:
            g = None
        _graph_cache[src] = g
    return _graph_cache[src]

def graph_origin(g, name, version):
    nodes, edges, roots = g["nodes"], g["edges"], g["roots"]
    want = g["norm"](name)
    targets = sorted(k for k, n in nodes.items()
                     if g["norm"](n["name"]) == want and n["version"] == version)
    if not targets:
        return None
    tset, rset = set(targets), set(roots)
    out = {}
    # the source: only when every instance agrees (two copies from two sources → no claim)
    kinds = {(nodes[k]["source"], nodes[k]["where"]) for k in targets}
    if len(kinds) == 1:
        kind, where = next(iter(kinds))
        if kind in LOCAL_SOURCES or kind in OTHER_SOURCES:
            out["source"] = kind
            if where:
                out["where"] = where
    rooted = len(roots) > 1
    def label(k):
        return nodes[k]["name"] or "(root)"
    if tset <= rset:
        out["how"] = "self"
    elif tset & rset:
        pass    # roots and non-roots share the name and version: no claim on how
    elif roots:
        direct_of = [r for r in roots if tset & set(edges.get(r, []))]
        if direct_of:
            out["how"] = "direct"
            if rooted:
                chains = sorted({(label(r),) for r in direct_of})
                out["chains"] = [list(c) for c in chains[:ORIGIN_MAX_CHAINS]]
                if len(chains) > ORIGIN_MAX_CHAINS:
                    out["more"] = len(chains) - ORIGIN_MAX_CHAINS
        else:
            # distance to the nearest instance, walking the edges backwards
            rev = {}
            for a, outs in edges.items():
                for b in outs:
                    rev.setdefault(b, []).append(a)
            dist, queue = {t: 0 for t in targets}, list(targets)
            while queue:
                b = queue.pop(0)
                for a in rev.get(b, []):
                    if a not in dist:
                        dist[a] = dist[b] + 1
                        queue.append(a)
            chains = set()
            for r in roots:
                for d in edges.get(r, []):
                    if d not in dist or d in rset:
                        continue
                    chain, cur = [d], d
                    while dist[cur] > 1:    # one shortest route: the smallest next name
                        cur = min((c for c in edges.get(cur, []) if dist.get(c) == dist[cur] - 1),
                                  key=lambda c: (label(c), c))
                        chain.append(cur)
                    names = tuple(([label(r)] if rooted else []) + [label(c) for c in chain])
                    chains.add(names)
            if chains:
                ordered = sorted(chains, key=lambda c: (len(c), c))
                keep = [c for c in ordered if len(c) <= ORIGIN_MAX_LEN][:ORIGIN_MAX_CHAINS]
                out["how"] = "transitive"
                out["chains"] = [list(c) for c in keep]
                if len(ordered) > len(keep):
                    out["more"] = len(ordered) - len(keep)
        if rooted and "how" in out and out["how"] != "self":
            out["rooted"] = True
    return out or None

def package_origin(src, name, version):
    try:
        g = lock_graph(src)
        return graph_origin(g, name, version) if g else None
    except Exception:
        return None

# ============================ PART 2 — render side (T2) ======================
# --- origin on the row (render side) -----------------------------------------
# norm_origin: the one gate every origin passes before it is shown — a record
# fresh from the scan or read back from a saved state (possibly hand-edited or
# written by another version). Anything unexpected loses its label; None = no
# label at all. Never raises.
def norm_origin(o):
    if not isinstance(o, dict):
        return None
    out = {}
    if o.get("how") in ("self", "direct", "transitive"):
        out["how"] = o["how"]
        chains = []
        for c in o.get("chains") if isinstance(o.get("chains"), list) else []:
            if isinstance(c, list) and 0 < len(c) <= 20 and all(isinstance(x, str) and x for x in c):
                chains.append([x[:120] for x in c])
        out["chains"] = chains[:3]
        m = o.get("more")
        out["more"] = m if isinstance(m, int) and not isinstance(m, bool) and m > 0 else 0
        out["rooted"] = o.get("rooted") is True
    if o.get("source") in LOCAL_SOURCES + OTHER_SOURCES:
        out["source"] = o["source"]
        out["where"] = o["where"][:200] if isinstance(o.get("where"), str) else ""
    return out or None

ARROW = " → "
def _route(names):            # a long route keeps its ends: first, …, last two
    return ARROW.join(names if len(names) <= 4 else [names[0], "…"] + names[-2:])

def origin_line(o, name):
    # (text, title) of the Package cell's second line, both plain (escape at use)
    how = o.get("how")
    if how == "self":
        if o.get("source") == "workspace" or (o.get("where") or ".") != ".":
            return "workspace member of this project", ""
        return "this project's own package", ""
    if how == "direct":
        roots = [c[0] for c in o["chains"]] if o["rooted"] else []
        if not roots:
            return "direct dependency", ""
        more = f" +{o['more']} more" if o["more"] else ""
        return "direct dependency of " + ", ".join(roots) + more, ""
    if how == "transitive":
        if not o["chains"]:
            return "transitive dependency", ""
        extra = len(o["chains"]) - 1 + o["more"]
        text = "via " + _route(o["chains"][0]) + (f" +{extra} more" if extra else "")
        title = "\n".join(ARROW.join(c + [name]) for c in o["chains"])
        if o["more"]:
            title += f"\n+{o['more']} more route(s)"
        return text, title
    return "", ""

SOURCE_WORDS = {"editable": "editable", "virtual": "the project itself", "directory": "folder",
                "path": "file", "workspace": "workspace folder", "git": "git", "url": "direct URL"}
REGISTRY_WORDS = {"pypi": ("PyPI", "PyPI"), "npm": ("the npm registry", "npm")}   # (noun, adjective)

def origin_parts(p, fid):
    # (badge, line, note_row) for a package row; "" each when there is nothing to show
    o = norm_origin(p.get("origin"))
    if o is None:
        return "", "", ""
    name = p["name"]
    badge = line = note = ""
    text, title = origin_line(o, name)
    if text:
        t = f' title="{html.escape(title)}"' if title else ""
        line = f'<span class="org"{t}>{html.escape(text)}</span>'
    src = o.get("source")
    if src:
        local = src in LOCAL_SOURCES
        badge = f'<span class="srcbadge{"" if local else " ext"}">{"local" if local else html.escape(src)}</span>'
        reg, rega = REGISTRY_WORDS.get((p.get("eco") or "").split(":", 1)[0].strip().lower(), ("the registry", "registry"))
        where = f', <code>{html.escape(o["where"])}</code>' if o["where"] else ""
        n = html.escape(name)
        if local:
            body = (f'<b>Local package.</b> The lockfile installs <code>{n}</code> from a local source '
                    f'({SOURCE_WORDS[src]}{where}), not from {reg}. These advisories were matched by name '
                    f'against the {rega} package “{n}”. If this is your own code, this is most likely a '
                    f'false alarm; if it is a local copy of that library, the finding is real.')
        else:
            body = (f'<b>Not from the registry.</b> The lockfile installs <code>{n}</code> from a '
                    f'{SOURCE_WORDS[src]} source{where}, not from {reg}. These advisories were matched by '
                    f'name and version against the {rega} package “{n}”; they apply only if that source '
                    f'is the same library.')
        note = f'<tr class="orgnote" id="o-{fid}"><td colspan="6">{body}</td></tr>'
    return badge, line, note

# ============================ CLI (reference only) ===========================
if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] in ("uv", "npm"):
        g = (_uv_graph if sys.argv[1] == "uv" else _npm_graph)(sys.argv[2])
        if g is None:
            print("no graph"); sys.exit(0)
        print("roots:", g["roots"])
        done = set()
        for k in sorted(g["nodes"], key=str):
            n = g["nodes"][k]
            if (n["name"], n["version"]) in done:
                continue
            done.add((n["name"], n["version"]))
            print(f'{n["name"]!s:20} {n["version"]:12}', json.dumps(graph_origin(g, n["name"], n["version"])))
    elif sys.argv[1:] == ["demo"]:

        cases = [
            ("srp", "PyPI", {"source": "editable", "where": ".", "how": "self"}),
            ("urllib3", "PyPI", {"how": "transitive", "chains": [["boto3", "botocore"]]}),
            ("pyyaml", "PyPI", {"how": "direct"}),
            ("jinja2", "PyPI", {"source": "directory", "where": "vendor/jinja2", "how": "direct", "chains": [["srp"]], "rooted": True}),
            ("libb", "PyPI", {"source": "editable", "where": "packages/libb", "how": "self"}),
            ("ms", "npm", {"how": "transitive", "chains": [["app", "express", "debug"], ["app", "localdep", "debug"]], "rooted": True, "more": 2}),
            ("six", "PyPI", {"how": "transitive", "chains": [["a", "b", "c", "d", "e", "f"]]}),
            ("h", "npm", {"source": "git", "where": "git+ssh://github.com/x/h.git#abc"}),
            ("t", "PyPI", {"how": "transitive", "chains": [], "more": 1}),
            ("<b>x", "PyPI", {"how": "transitive", "chains": [["<script>alert(1)</script>", "a\"b"]], "source": "path", "where": "<img src=x>"}),
            ("bad", "PyPI", "string"), ("bad2", "PyPI", {"how": "weird", "source": "nope"}),
            ("bad3", "PyPI", {"how": "transitive", "chains": "x", "more": True, "source": "git", "where": 5}),
            ("none", "PyPI", None),
        ]
        for name, eco, o in cases:
            b, l, n = origin_parts({"name": name, "eco": eco, "origin": o}, "f-0123456789ab")
            print(f"## {name}\n  badge: {b}\n  line:  {l}\n  note:  {n}")
    else:
        print(__doc__); sys.exit(2)
