#!/usr/bin/env python3
"""Generates docs/pipeline-diagram.svg (standard library only).

Edit the text and positions in the "THE DIAGRAM" section, then run:
    python3 docs/diagram/build_diagram.py

The helpers below are the whole technique:
  group()  a dashed boundary (a "place")        card()   a box: icon + name + one line
  chip()   a small label box                      pill()   a caption that sits on an arrow
  arrow()  a line with an arrowhead               banner() a colored section headline
"""
from pathlib import Path
from xml.sax.saxutils import escape

# --- palette: color carries meaning -------------------------------------------
PALETTE = {
    "quality":  ("#2F6FDE", "#EAF1FD"),   # blue:   tests and builds
    "security": ("#7A4FD6", "#F1EBFC"),   # purple: security scans
    "build":    ("#E8832A", "#FDF1E4"),   # orange: the artifact
    "deploy":   ("#2E9E6A", "#E6F6EE"),   # green:  environments
    "gate":     ("#D9534F", "#FCEAEA"),   # red:    human decision
    "teal":     ("#2B8C84", "#E4F3F1"),   # teal:   titles, safety story
    "neutral":  ("#6B7280", "#F5F6F8"),
}
TEXT, MUTED = "#1F2937", "#6B7280"
FONT = "-apple-system, 'Segoe UI', Helvetica, Arial, sans-serif"

out = []
def add(s): out.append(s)

def text(x, y, s, size=13, weight="normal", fill=TEXT, anchor="start"):
    add(f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" '
        f'font-weight="{weight}" fill="{fill}" text-anchor="{anchor}">{escape(s)}</text>')

def group(x, y, w, h, label, kind="neutral"):
    stroke, _ = PALETTE[kind]
    add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" fill="none" '
        f'stroke="{stroke}" stroke-width="1.6" stroke-dasharray="7 5"/>')
    text(x + 16, y + 24, label, 13, "bold", stroke)

def card(x, y, w, h, icon, title, lines, kind="quality", center=False):
    stroke, fill = PALETTE[kind]
    add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{fill}" '
        f'stroke="{stroke}" stroke-width="2"/>')
    if center:
        cx = x + w / 2
        text(cx, y + 36, icon, 26, anchor="middle")
        text(cx, y + 62, title, 14, "bold", anchor="middle")
        for i, ln in enumerate(lines):
            text(cx, y + 82 + i * 15, ln, 11.5, fill=MUTED, anchor="middle")
    else:
        text(x + 18, y + h / 2 + 9, icon, 26)
        text(x + 60, y + 28, title, 14.5, "bold")
        for i, ln in enumerate(lines):
            text(x + 60, y + 48 + i * 16, ln, 12, fill=MUTED)

def chip(x, y, w, label, kind="quality"):
    stroke, fill = PALETTE[kind]
    add(f'<rect x="{x}" y="{y}" width="{w}" height="30" rx="15" fill="{fill}" '
        f'stroke="{stroke}" stroke-width="1.6"/>')
    text(x + w / 2, y + 20, label, 12.5, "bold", anchor="middle")

def pill(cx, cy, label):
    w = len(label) * 6.4 + 22
    add(f'<rect x="{cx - w/2:.0f}" y="{cy - 12}" width="{w:.0f}" height="24" rx="6" '
        f'fill="#FFFFFF" stroke="#C9CED6" stroke-width="1"/>')
    text(cx, cy + 4, label, 11.5, fill=TEXT, anchor="middle")

def arrow(x1, y1, x2, y2, color="#4B5563"):
    add(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" '
        f'stroke-width="2" marker-end="url(#head)"/>')

def banner(x, y, w, label, kind="quality"):
    stroke, _ = PALETTE[kind]
    add(f'<rect x="{x}" y="{y}" width="{w}" height="38" rx="6" fill="{stroke}"/>')
    text(x + w / 2, y + 25, label, 16, "bold", "#FFFFFF", "middle")

# ==============================  THE DIAGRAM  ================================
W, H = 1200, 1060
add(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
    f'role="img" aria-label="CI/CD pipeline from feature branch to production on Azure">')
add('<defs><marker id="head" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" '
    'orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#4B5563"/></marker></defs>')
add(f'<rect width="{W}" height="{H}" fill="#FFFFFF"/>')

# title: a colored pill, then plain words
add('<rect x="30" y="26" width="430" height="58" rx="10" fill="#2B8C84"/>')
text(245, 64, "CI/CD on Azure Explained", 28, "bold", "#FFFFFF", "middle")
text(482, 64, "from feature branch to production", 26, "bold")

# ---- left story ----
banner(30, 112, 730, "How a change reaches production", "quality")

card(50, 170, 205, 84, "👩‍💻", "Engineer", ["Works on a", "feature branch"], "quality")
card(275, 170, 205, 84, "🌿", "Feature branch", ["Tested on every", "push"], "quality")
card(500, 170, 245, 84, "🔀", "Pull request", ["Into protected main;", "checks must pass"], "quality")
arrow(255, 212, 275, 212); arrow(480, 212, 500, 212)

arrow(395, 254, 395, 296)
pill(395, 274, "required checks run in parallel")
group(50, 298, 695, 128, "Required checks on every pull request", "security")
chip(70, 336, 200, "Unit tests", "quality")
chip(290, 336, 200, "Terraform validate", "quality")
chip(510, 336, 215, "Docker build", "quality")
chip(70, 378, 200, "Secret scan", "security")
chip(290, 378, 200, "Dependency scan", "security")
chip(510, 378, 215, "CodeQL + workflow lint", "security")

arrow(395, 426, 395, 468)
pill(395, 446, "all green, a person merges to main")
card(50, 470, 695, 74, "📦", "Build once", ["One container image, identified by its digest, stored in GHCR. It is never rebuilt."], "build")

arrow(395, 544, 395, 584)
pill(395, 564, "scan the exact image")
card(50, 586, 695, 74, "🛡️", "Image scan", ["Trivy blocks fixable HIGH and CRITICAL findings, so a bad image reaches no environment."], "security")

arrow(395, 660, 395, 702)
pill(395, 681, "the same digest is promoted")
group(30, 704, 730, 218, "Azure Container Apps (scale to zero)", "deploy")
cw, gap, x0, y0, ch = 150, 30, 55, 740, 150
card(x0, y0, cw, ch, "🧪", "Dev", ["Smoke test:", "right build?"], "deploy", True)
card(x0 + (cw + gap), y0, cw, ch, "🔍", "Staging", ["Smoke test +", "integration tests"], "deploy", True)
card(x0 + 2 * (cw + gap), y0, cw, ch, "🙋", "Approval gate", ["A person approves;", "never the author"], "gate", True)
card(x0 + 3 * (cw + gap), y0, cw, ch, "🚀", "Prod", ["Same image,", "same checks"], "deploy", True)
for i in range(3):
    ax = x0 + (i + 1) * cw + i * gap
    arrow(ax + 2, y0 + 75, ax + gap - 2, y0 + 75)
text(395, 908, "Each stage logs in with a short-lived token (OIDC). No stored password.", 12, fill=MUTED, anchor="middle")

# proof
card(30, 946, 730, 62, "✅", "Proof", ["/version reports the same commit SHA in dev, staging and prod."], "deploy")

# ---- right story ----
banner(800, 112, 370, "What keeps it safe", "teal")
rights = [
    ("🔑", "Passwordless login", ["OIDC: Azure trusts a short-lived", "token from this repo and environment."], "teal"),
    ("🔒", "Least privilege", ["The pipeline can change one", "resource group, nothing else."], "teal"),
    ("👥", "Code owners", ["DevOps must review pipeline and", "infrastructure changes."], "teal"),
    ("🚦", "Environment rules", ["Only main can deploy. Prod needs", "an approval. One deploy at a time."], "teal"),
    ("⏳", "Expiring exceptions", ["An accepted risk has a reason, an", "owner and an expiry date."], "teal"),
    ("📅", "Weekly rescans", ["New vulnerabilities are found with", "no code change."], "teal"),
]
ry = 170
for icon, title, lines, kind in rights:
    card(800, ry, 370, 84, icon, title, lines, kind)
    ry += 100

card(800, ry, 370, 84, "💡", "Why it matters", ["Fewer surprises in production, and a", "record of who approved each release."], "deploy")

# legend
lx = 800
text(lx, 962, "Colors", 12, "bold", MUTED)
legend = [("quality", "Quality checks"), ("security", "Security"), ("build", "Build"), ("deploy", "Deploy"), ("gate", "Human approval")]
for i, (k, label) in enumerate(legend):
    stroke, fill = PALETTE[k]
    xx = lx + (i % 3) * 125
    yy = 985 + (i // 3) * 26
    add(f'<rect x="{xx}" y="{yy-11}" width="14" height="14" rx="3" fill="{fill}" stroke="{stroke}" stroke-width="2"/>')
    text(xx + 20, yy + 1, label, 11.5, fill=MUTED)

text(W / 2, 1042, "GitHub Actions  ·  Terraform  ·  .NET 10  ·  Azure Container Apps", 12, fill=MUTED, anchor="middle")
add("</svg>")

target = Path(__file__).resolve().parent.parent / "pipeline-diagram.svg"
target.write_text("\n".join(out) + "\n", encoding="utf-8")
print(f"wrote {target}")
