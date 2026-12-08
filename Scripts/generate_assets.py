#!/usr/bin/env python3
"""Generates the app's vector artwork as SwiftUI shapes, so nothing is redrawn by hand:

- Sources/Marathon/Brand/MarathonMark.swift from the marathon brand masters
  (dateo/marathon docs/images/brand/*.svg): the symbol, its small cut, the wordmark and the
  wordmark with "by dateo", one shape per colour group (m, word, endorsement).
- Sources/Marathon/Brand/LucideIcons.swift from lucide-react's icon data (ISC licence), the icon
  set of the dateo Design System: stroke 2 on a 24 grid, round caps and joins.

Usage:
  python3 -I Scripts/generate_assets.py \
      --brand ../marathon/docs/images/brand \
      --lucide ../marathon/broker/webui/node_modules/lucide-react/dist/esm/icons

Only the Python standard library is used.
"""
import argparse
import math
import os
import re

ICONS = [
    # meaning in the app                      lucide name
    "inbox", "bot", "messages-square", "chart-column", "ellipsis",
    "clock", "message-circle-question", "list-checks", "hourglass", "unplug", "hand",
    "loader-circle", "circle-check", "circle-x", "triangle-alert", "info",
    "check", "x", "plus", "search", "copy", "trash-2", "refresh-cw", "rotate-cw",
    "server", "plug", "plug-zap", "settings-2", "settings", "log-in", "log-out", "key-round",
    "arrow-up", "square", "chevron-right", "chevron-down", "square-terminal",
    "coins", "gauge", "database-zap", "file-text", "pencil", "power", "play",
    "folder", "git-branch", "bell", "funnel", "qr-code", "clipboard-paste", "wifi-off",
    "container", "moon", "keyboard", "rotate-ccw", "users", "radio-tower", "cpu", "user-plus",
    "mic", "paperclip", "camera", "image", "file", "external-link", "eye", "code",
    "git-pull-request", "circle-dot", "sparkles", "library", "globe", "wrench", "book-open",
    "share", "sun", "monitor", "circle-user", "table", "chevron-left", "chevron-up",
]

NUM = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def fmt(v):
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def pt(x, y):
    return f"CGPoint(x: {fmt(x)}, y: {fmt(y)})"


def tokenize(d):
    i, out = 0, []
    while i < len(d):
        c = d[i]
        if c.isalpha():
            out.append(c)
            i += 1
        elif c in " ,\t\n":
            i += 1
        else:
            m = NUM.match(d, i)
            if not m:
                raise ValueError(f"bad path data at {d[i:i+20]!r}")
            out.append(m.group())
            i = m.end()
    return out


def arc_to_beziers(x1, y1, rx, ry, phi, large, sweep, x2, y2):
    """SVG endpoint arc to cubic Bézier segments (SVG 1.1 implementation notes, F.6)."""
    if (x1, y1) == (x2, y2):
        return []
    if rx == 0 or ry == 0:
        return [("L", x2, y2)]
    rx, ry = abs(rx), abs(ry)
    cp, sp = math.cos(math.radians(phi)), math.sin(math.radians(phi))
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = (x1p ** 2) / (rx ** 2) + (y1p ** 2) / (ry ** 2)
    if lam > 1:
        rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
    num = rx ** 2 * ry ** 2 - rx ** 2 * y1p ** 2 - ry ** 2 * x1p ** 2
    den = rx ** 2 * y1p ** 2 + ry ** 2 * x1p ** 2
    co = math.sqrt(max(0, num / den)) if den else 0
    if large == sweep:
        co = -co
    cxp, cyp = co * rx * y1p / ry, -co * ry * x1p / rx
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2

    def ang(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a

    t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
    dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not sweep and dt > 0:
        dt -= 2 * math.pi
    elif sweep and dt < 0:
        dt += 2 * math.pi
    n = max(1, math.ceil(abs(dt) / (math.pi / 2) - 1e-9))
    seg = dt / n
    k = 4 / 3 * math.tan(seg / 4)
    out = []
    t = t1
    for _ in range(n):
        c1, s1 = math.cos(t), math.sin(t)
        c2, s2 = math.cos(t + seg), math.sin(t + seg)
        p1 = (c1 - k * s1, s1 + k * c1)
        p2 = (c2 + k * s2, s2 - k * c2)
        p3 = (c2, s2)

        def tr(p):
            x, y = p[0] * rx, p[1] * ry
            return cp * x - sp * y + cx, sp * x + cp * y + cy

        a, b, c = tr(p1), tr(p2), tr(p3)
        out.append(("C", a[0], a[1], b[0], b[1], c[0], c[1]))
        t += seg
    return out


def path_ops(d):
    """Absolute Swift Path calls for an SVG path's d attribute."""
    toks = tokenize(d)
    ops, i, cmd = [], 0, None
    x = y = sx = sy = 0.0
    lc = None  # last control point for S/T
    lcmd = ""

    def nums(n):
        nonlocal i
        vals = [float(v) for v in toks[i:i + n]]
        i += n
        return vals

    while i < len(toks):
        if toks[i].isalpha():
            cmd = toks[i]
            i += 1
            if cmd in "Zz":
                ops.append("p.closeSubpath()")
                x, y = sx, sy
                lcmd = "Z"
                continue
        rel = cmd.islower()
        C = cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        if C == "M":
            a, b = nums(2)
            x, y = ox + a, oy + b
            sx, sy = x, y
            ops.append(f"p.move(to: {pt(x, y)})")
            cmd = "l" if rel else "L"
        elif C == "L":
            a, b = nums(2)
            x, y = ox + a, oy + b
            ops.append(f"p.addLine(to: {pt(x, y)})")
        elif C == "H":
            (a,) = nums(1)
            x = ox + a
            ops.append(f"p.addLine(to: {pt(x, y)})")
        elif C == "V":
            (b,) = nums(1)
            y = oy + b
            ops.append(f"p.addLine(to: {pt(x, y)})")
        elif C in "CS":
            if C == "C":
                a1, b1, a2, b2, a, b = nums(6)
                c1 = (ox + a1, oy + b1)
            else:
                a2, b2, a, b = nums(4)
                c1 = (2 * x - lc[0], 2 * y - lc[1]) if lcmd in "CS" and lc else (x, y)
            c2 = (ox + a2, oy + b2)
            x, y = ox + a, oy + b
            ops.append(f"p.addCurve(to: {pt(x, y)}, control1: {pt(*c1)}, control2: {pt(*c2)})")
            lc = c2
        elif C in "QT":
            if C == "Q":
                a1, b1, a, b = nums(4)
                c = (ox + a1, oy + b1)
            else:
                a, b = nums(2)
                c = (2 * x - lc[0], 2 * y - lc[1]) if lcmd in "QT" and lc else (x, y)
            x, y = ox + a, oy + b
            ops.append(f"p.addQuadCurve(to: {pt(x, y)}, control: {pt(*c)})")
            lc = c
        elif C == "A":
            rx, ry, phi = nums(3)
            # flags may be written without separators ("011")
            flags = []
            while len(flags) < 2:
                t = toks[i]
                flags.append(int(t[0]))
                rest = t[1:]
                if rest:
                    toks[i] = rest
                else:
                    i += 1
            a, b = nums(2)
            nx, ny = ox + a, oy + b
            for s in arc_to_beziers(x, y, rx, ry, phi, flags[0], flags[1], nx, ny):
                if s[0] == "L":
                    ops.append(f"p.addLine(to: {pt(s[1], s[2])})")
                else:
                    ops.append(f"p.addCurve(to: {pt(s[5], s[6])}, control1: {pt(s[1], s[2])}, control2: {pt(s[3], s[4])})")
            x, y = nx, ny
        else:
            raise ValueError(f"unsupported command {cmd}")
        lcmd = C
    return ops


def element_ops(tag, a):
    f = lambda k, dflt=0.0: float(a.get(k, dflt))
    if tag == "path":
        return path_ops(a["d"])
    if tag == "circle":
        r = f("r")
        return [f"p.addEllipse(in: CGRect(x: {fmt(f('cx') - r)}, y: {fmt(f('cy') - r)}, width: {fmt(2 * r)}, height: {fmt(2 * r)}))"]
    if tag == "ellipse":
        rx, ry = f("rx"), f("ry")
        return [f"p.addEllipse(in: CGRect(x: {fmt(f('cx') - rx)}, y: {fmt(f('cy') - ry)}, width: {fmt(2 * rx)}, height: {fmt(2 * ry)}))"]
    if tag == "rect":
        rx = f("rx", a.get("ry", 0))
        ry = f("ry", a.get("rx", 0))
        r = f"CGRect(x: {fmt(f('x'))}, y: {fmt(f('y'))}, width: {fmt(f('width'))}, height: {fmt(f('height'))})"
        if rx or ry:
            return [f"p.addRoundedRect(in: {r}, cornerSize: CGSize(width: {fmt(rx)}, height: {fmt(ry)}))"]
        return [f"p.addRect({r})"]
    if tag == "line":
        return [f"p.move(to: {pt(f('x1'), f('y1'))})", f"p.addLine(to: {pt(f('x2'), f('y2'))})"]
    if tag in ("polyline", "polygon"):
        v = [float(n) for n in NUM.findall(a["points"])]
        pts = list(zip(v[0::2], v[1::2]))
        out = [f"p.move(to: {pt(*pts[0])})"] + [f"p.addLine(to: {pt(*q)})" for q in pts[1:]]
        if tag == "polygon":
            out.append("p.closeSubpath()")
        return out
    raise ValueError(f"unsupported element {tag}")


def camel(name):
    parts = name.split("-")
    s = parts[0] + "".join(p.capitalize() for p in parts[1:])
    return f"`{s}`" if s in ("repeat", "default", "in", "is") else s


def lucide(icons_dir):
    cases, bodies = [], []
    for name in ICONS:
        src = open(os.path.join(icons_dir, f"{name}.mjs")).read()
        alias = re.search(r"export \{ default \} from './([\w-]+)\.mjs'", src)
        if alias:  # a renamed icon re-exports its new name
            src = open(os.path.join(icons_dir, f"{alias.group(1)}.mjs")).read()
        start = src.index("node: [") + len("node: [")
        node = src[start: src.index("\n};", start)]
        ops = []
        for tag, attrs in re.findall(r'\[\s*"(\w+)",\s*\{([^}]*)\}\s*\]', node):
            a = dict(re.findall(r'(\w+):\s*"([^"]*)"', attrs))
            ops += element_ops(tag, a)
        c = camel(name)
        cases.append(f"    case {c} = \"{name}\"")
        body = "\n".join(f"                {o}" for o in ops)
        bodies.append(f"        case .{c.strip('`')}:\n            return Path {{ p in\n{body}\n            }}")
    return f"""// Generated by Scripts/generate_assets.py from lucide-react (ISC licence). Do not edit.
import SwiftUI

/// The Lucide icons the app uses, on Lucide's 24-unit grid.
enum Lucide: String, CaseIterable, Sendable {{
{chr(10).join(cases)}

    /// The icon's outline in 24 × 24 units.
    var unitPath: Path {{
        switch self {{
{chr(10).join(bodies)}
        }}
    }}
}}
"""


def brand(brand_dir):
    marks = {
        "symbol": "marathon-symbol-light.svg",
        "symbolSmall": "marathon-symbol-small-light.svg",
        "wordmark": "marathon-wordmark-light.svg",
        "wordmarkByDateo": "marathon-wordmark-by-dateo-light.svg",
    }
    parts_out, cases = [], []
    for key, file in marks.items():
        s = open(os.path.join(brand_dir, file)).read()
        vb = [float(v) for v in re.search(r'viewBox="([^"]+)"', s).group(1).split()]
        groups = re.findall(r'<g id="(\w+)">(.*?)</g>', s, re.S) or [("symbol", s)]
        part_cases = []
        for gid, body in groups:
            ops = []
            for d in re.findall(r' d="([^"]+)"', body):
                ops += path_ops(d)
            role = {"symbol": "m", "wordmark": "word", "endorsement": "endorsement"}[gid]
            inner = "\n".join(f"                {o}" for o in ops)
            part_cases.append(f"        case (.{key}, .{role}):\n            return Path {{ p in\n{inner}\n            }}")
        roles = ", ".join("." + {"symbol": "m", "wordmark": "word", "endorsement": "endorsement"}[g] for g, _ in groups)
        cases.append((key, vb, roles))
        parts_out += part_cases
    kinds = "\n".join(f"    case {k}" for k, _, _ in cases)
    sizes = "\n".join(f"        case .{k}: return CGSize(width: {fmt(vb[2])}, height: {fmt(vb[3])})" for k, vb, _ in cases)
    roles = "\n".join(f"        case .{k}: return [{r}]" for k, _, r in cases)
    return f"""// Generated by Scripts/generate_assets.py from the marathon brand masters
// (dateo/marathon docs/images/brand). Do not edit; never redraw the mark.
import SwiftUI

enum MarathonMarkKind: CaseIterable, Sendable {{
{kinds}

    /// The master's viewBox.
    var size: CGSize {{
        switch self {{
{sizes}
        }}
    }}

    var parts: [MarathonMarkPart] {{
        switch self {{
{roles}
        }}
    }}
}}

/// The mark's colour groups: the m and its point (`brand`), "arathon" (`fg`), "by dateo" (`fg-muted`).
enum MarathonMarkPart: Sendable {{
    case m, word, endorsement
}}

extension MarathonMarkKind {{
    /// One colour group's outline in the master's units.
    func unitPath(_ part: MarathonMarkPart) -> Path {{
        switch (self, part) {{
{chr(10).join(parts_out)}
        default:
            return Path()
        }}
    }}
}}
"""


# The brand icons the app bundles. The web UI has two more; this repository
# keeps those names out of its sources (Scripts/hooks), so agents with them show
# their colour instead.
BRAND_ICON_KEYS = ["nvidia", "amd", "ai"]


def brand_icons(js_file):
    """The agents' brand icons (Simple Icons, CC0-1.0) from the web UI's
    lib/brandicons.js: filled paths on a 24-unit grid with the brand colour
    ("currentColor" follows the text). Entries without a path are generic and
    drawn with a Lucide icon by the app."""
    src = open(js_file).read()
    cases, titles, colours, bodies = [], [], [], []
    for key, body in re.findall(r'^\s*(\w+):\s*\{(.*?)\},?\s*$', src, re.M | re.S):
        title = re.search(r'title:\s*"([^"]*)"', body)
        colour = re.search(r'color:\s*"([^"]*)"', body)
        d = re.search(r'path:\s*"([^"]*)"', body)
        if not title or key not in BRAND_ICON_KEYS:
            continue
        cases.append(f"    case {key}")
        titles.append(f"        case .{key}: return \"{title.group(1)}\"")
        c = colour.group(1) if colour else "currentColor"
        colours.append(f"        case .{key}: return {('nil' if c == 'currentColor' else chr(34) + c + chr(34))}")
        if d:
            inner = "\n".join(f"                {o}" for o in path_ops(d.group(1)))
            bodies.append(f"        case .{key}:\n            return Path {{ p in\n{inner}\n            }}")
        else:
            bodies.append(f"        case .{key}:\n            return nil")
    return f"""// Generated by Scripts/generate_assets.py from marathon's web UI
// (broker/webui/src/lib/brandicons.js: Simple Icons, CC0-1.0). Do not edit.
// The logos stay their owners' trademarks; they only say what an agent runs on.
import SwiftUI

/// The icons an admin can give an agent (`look.icon` in /api/activity).
enum AgentBrandIcon: String, CaseIterable, Sendable {{
{chr(10).join(cases)}

    var title: String {{
        switch self {{
{chr(10).join(titles)}
        }}
    }}

    /// The brand colour as hex; nil follows the text colour.
    var hexColour: String? {{
        switch self {{
{chr(10).join(colours)}
        }}
    }}

    /// The logo, filled, in 24 × 24 units; nil for the generic icon.
    var unitPath: Path? {{
        switch self {{
{chr(10).join(bodies)}
        }}
    }}
}}
"""


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--brand", required=True)
    ap.add_argument("--lucide", required=True)
    ap.add_argument("--brand-icons", required=True)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "Sources", "Marathon", "Brand"))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    with open(os.path.join(args.out, "LucideIcons.swift"), "w") as f:
        f.write(lucide(args.lucide))
    with open(os.path.join(args.out, "MarathonMark.swift"), "w") as f:
        f.write(brand(args.brand))
    with open(os.path.join(args.out, "AgentBrandIcons.swift"), "w") as f:
        f.write(brand_icons(args.brand_icons))
    print("wrote", args.out)
