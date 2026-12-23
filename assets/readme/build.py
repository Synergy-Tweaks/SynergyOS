"""Draws the animated readme images, in a dark and a light version.

    python assets/readme/build.py            scenes only, needs nothing but Python 3.9+
    python assets/readme/build.py --banner   also the banner, needs Pillow

Option names, status messages, services and SOS scripts are read from the playbook, so run
this again after changing them. It stops with an error if a scene shows something the
playbook no longer does. Every scene rests on a correct still picture, which is what people
with reduced motion see.
"""
import base64
import io
import re
import sys
import xml.etree.ElementTree as ET
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent
SOS = ROOT / "src/Executables/SOS/2. Main Configuration"

THEMES = {
    "dark": dict(bg="#0b0c0f", panel="#14171c", line="#30343d", soft="#252931", text="#e8ebf0", dim="#9aa2b0",
                 accent="#4aa8ff", on="#1a91ff", chip="#15181e", lit="#143a5e", littext="#ffffff", select="#23272f",
                 track="#1b1f26", knob="#aab2bf", icon="#c9d0db", app="#59616f", silk="#cfd8e6", silkop=".34"),
    "light": dict(bg="#f6f7f9", panel="#ffffff", line="#d3d8e0", soft="#e6e9ee", text="#1b1f27", dim="#5a6372",
                  accent="#0b6fd1", on="#0b78e3", chip="#eceff3", lit="#d3e8fd", littext="#0a4a8c", select="#e9eef5",
                  track="#ffffff", knob="#5a6372", icon="#7c889b", app="#aeb6c3", silk="#7f8ea6", silkop=".3"),
}
POINTER = "M0 0v30l8-7 6 13 6-3-6-12h11z"


# --- facts from the playbook ---
def read(path):
    return (ROOT / path).read_text(encoding="utf-8-sig")


CONF = ET.fromstring(read("src/playbook.conf").encode("utf-8"))
TASKS = "\n".join(p.read_text(encoding="utf-8-sig") for p in sorted((ROOT / "src/Configuration").rglob("*.yml")))


def need(condition, message):
    if not condition:
        sys.exit(f"The playbook changed: {message}. Update this scene in {Path(__file__).name}.")


def page_with(option):
    """The setup page that contains an option: description, notes and (name, text, ticked) rows."""
    for page in CONF.find("FeaturePages"):
        rows = []
        for item in page.find("Options"):
            name = (item.findtext("Name") or "").strip()
            ticked = item.get("IsChecked", "").lower() == "true" or name == page.get("DefaultOption", "-")
            rows.append((name, (item.findtext("Text") or "None").strip(), ticked))
        if option in [r[0] for r in rows]:
            note = lambda tag: page.find(tag).get("Text") if page.find(tag) is not None else ""
            return dict(title=page.get("Description"), top=note("TopLine"), bottom=note("BottomLine"), rows=rows)
    need(False, f"option '{option}' is gone")


def status(text):
    need(re.search(rf"tatus: ['\"]{re.escape(text)}['\"]", TASKS), f"status '{text}' is gone")
    return text


# --- drawing helpers ---
def text(x, y, value, cls="", anchor="", extra=""):
    attrs = (f' class="{cls}"' if cls else "") + (f' text-anchor="{anchor}"' if anchor else "") + extra
    return f'<text x="{x}" y="{y}"{attrs}>{escape(value)}</text>'


def pointer(cls="c"):
    return f'<path class="{cls}" d="{POINTER}" fill="#fff" stroke="#0b0c0f" stroke-width="1.5"/>'


def frames(name, seconds, stops, timing="ease-in-out"):
    """CSS for one class; stops maps percent (or a tuple of percents) to declarations."""
    body = "".join(",".join(f"{p:g}%" for p in (k if isinstance(k, tuple) else (k,))) + "{" + v + "}" for k, v in stops.items())
    return f".{name}{{animation:{name} {seconds}s {timing} infinite}}@keyframes {name}{{{body}}}\n"


def visible(name, seconds, start, end, fade=1.5):
    """Shown between two moments of the loop, hidden otherwise."""
    stops = {}
    if start <= 0:
        stops[(0, end)] = "opacity:1"
        stops[(end + fade, 100 - fade)] = "opacity:0"
        stops[100] = "opacity:1"
    else:
        stops[(0, start)] = "opacity:0"
        stops[(start + fade, min(end, 100 - fade))] = "opacity:1"
        stops[(min(end + fade, 100), 100)] = "opacity:0"
    return frames(name, seconds, stops)


def at(x, y):
    return f"transform:translate({x}px,{y}px)"


def save(name, label, draw, size=(640, 340), font=21):
    width, height = size
    for theme, colors in THEMES.items():
        body, css = draw(colors)
        svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" role="img" aria-label="{escape(label)}">
<title>{escape(label)}</title>
<defs>
<linearGradient id="silk" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="{colors['silk']}" stop-opacity="0"/><stop offset=".55" stop-color="{colors['silk']}" stop-opacity="{colors['silkop']}"/><stop offset="1" stop-color="{colors['silk']}" stop-opacity="0"/></linearGradient>
<clipPath id="card"><rect width="{width}" height="{height}" rx="20"/></clipPath>
</defs>
<style>
text{{font-family:"Segoe UI",system-ui,-apple-system,"Helvetica Neue",Arial,sans-serif;font-size:{font}px;fill:{colors['text']}}}
.dim{{fill:{colors['dim']}}}.b{{font-weight:600}}
{css.strip()}
@media (prefers-reduced-motion:reduce){{*{{animation:none!important}}}}
</style>
<g clip-path="url(#card)"><rect width="{width}" height="{height}" fill="{colors['bg']}"/>
<g fill="none" stroke="url(#silk)" transform="scale({width / 640:g} {height / 340:g})"><path d="M-40 330C180 330 380 250 700 20" stroke-width="46" opacity=".32"/><path d="M-40 372C220 352 430 270 700 74" stroke-width="3"/></g>
{body}
</g>
<rect x="1" y="1" width="{width - 2}" height="{height - 2}" rx="19" fill="none" stroke="{colors['line']}" stroke-width="2"/>
</svg>
"""
        ET.fromstring(svg)
        (OUT / f"{name}-{theme}.svg").write_text(svg, encoding="utf-8", newline="\n")
    print("drew", name)


def option_row(c, x, y, label, ticked, radio=False, size=26):
    if radio:
        mark = f'<circle cx="{x + 13}" cy="{y + 13}" r="12" fill="none" stroke="{c["accent"] if ticked else c["dim"]}" stroke-width="2"/>'
        mark += f'<circle cx="{x + 13}" cy="{y + 13}" r="6" fill="{c["accent"]}"/>' if ticked else ""
    elif ticked:
        mark = f'<rect x="{x}" y="{y}" width="{size}" height="{size}" rx="5" fill="{c["on"]}"/><path d="M{x + 6} {y + 13}l5 6 9-11" fill="none" stroke="#fff" stroke-width="3"/>'
    else:
        mark = f'<rect x="{x + 1}" y="{y + 1}" width="{size - 2}" height="{size - 2}" rx="5" fill="none" stroke="{c["dim"]}" stroke-width="2"/>'
    return mark + text(x + size + 16, y + 20, label)


# --- scenes ---
def install(c):
    """Setup from the first choice to the last status message."""
    loop = 18
    browser, general, security = page_with("browser-brave"), page_with("syntoolkit"), page_with("disable-defender")
    need([r[0] for r in browser["rows"] if r[2]] == ["browser-brave"], "Brave is no longer the default browser")
    need(not any(r[2] for r in security["rows"]), "a security option is ticked by default")
    steps = [status(s) for s in ("Copying Files", "Installing Brave", "Disabling Windows Updates", "Removing AppX Packages",
                                 "Configuring Privacy", "Disabling Services", "Finalizing")]
    head = lambda page: text(76, 134, page["title"], "b") + text(76, 170, page["top"], "dim")
    button = f'<rect x="1066" y="378" width="138" height="48" rx="8" fill="{c["on"]}"/>' + text(1135, 410, "Next", "w", "middle")

    tiles = ""
    for i, (_, label, ticked) in enumerate(browser["rows"]):
        x = 76 + i * 284
        tiles += f'<rect x="{x}" y="204" width="264" height="120" rx="12" fill="{c["select"] if ticked else "none"}" stroke="{c["accent"] if ticked else c["line"]}" stroke-width="{3 if ticked else 2}"/>'
        tiles += text(x + 132, 272, label, "b" if ticked else "", "middle")
    rows = lambda page, y, gap: "".join(option_row(c, 76, y + i * gap, r[1], r[2]) for i, r in enumerate(page["rows"]))
    log = ""
    css = f".w{{fill:#fff}}.p1,.p3,.p4,.s{{opacity:0}}.c{{{at(1176, 404)}}}\n"
    first, gap = 64, 4.5
    for i, step in enumerate(steps):
        x, y = 76 + (i // 4) * 560, 176 + (i % 4) * 52
        log += f'<g class="s s{i}"><circle cx="{x + 13}" cy="{y}" r="13" fill="{c["on"]}"/><path d="M{x + 7} {y}l5 6 8-11" fill="none" stroke="#fff" stroke-width="3"/>{text(x + 42, y + 8, step)}</g>'
        css += visible(f"s{i}", loop, first + i * gap, 98.5, 1)
    body = f"""<rect x="40" y="32" width="1200" height="416" rx="14" fill="{c['panel']}" stroke="{c['line']}" stroke-width="2"/>
<path d="M40 84H1240" stroke="{c['line']}" stroke-width="2"/>{text(76, 67, CONF.findtext("Title").strip(), "dim")}
<g class="p1">{head(browser)}{tiles}{text(76, 410, browser["bottom"], "dim")}{button}</g>
<g class="p2">{text(76, 134, general["title"], "b")}{rows(general, 172, 50)}{button}</g>
<g class="p3">{text(76, 134, security["title"], "b")}{text(76, 170, security["top"], "dim")}{rows(security, 206, 54)}{text(76, 410, security["bottom"], "dim")}{button}</g>
<g class="p4">{text(76, 134, "Applying SynergyOS", "b")}{log}<rect x="76" y="404" width="1128" height="8" rx="4" fill="{c['soft']}"/><rect class="bar" x="76" y="404" width="1128" height="8" rx="4" fill="{c['on']}"/></g>
{pointer()}"""
    css += visible("p1", loop, 0, 20) + visible("p2", loop, 20, 41) + visible("p3", loop, 41, 60) + visible("p4", loop, 60, 98.5)
    css += ".bar{transform-box:fill-box;transform-origin:left}" + frames("bar", loop, {(0, 62): "transform:scaleX(0)", (96, 100): "transform:scaleX(1)"}, "linear")
    css += frames("c", loop, {(0, 5): "opacity:1;" + at(760, 290), (14, 24): "opacity:1;" + at(1176, 404), 32: "opacity:1;" + at(470, 230),
                              (39, 45): "opacity:1;" + at(1176, 404), 52: "opacity:1;" + at(560, 260), 59: "opacity:1;" + at(1176, 404),
                              (62, 98): "opacity:0;" + at(1176, 404), 100: "opacity:1;" + at(760, 290)})
    return body, css


def services(c):
    """Real services light up, then switch off one after another."""
    disabled = re.findall(r"name: '([^']+)', operation: change, startup: 4", TASKS)
    names = ["DiagTrack", "WerSvc", "Fax", "MapsBroker", "RetailDemo", "bam", "lfsvc", "PhoneSvc", "Spooler", "wisvc", "BDESVC",
             "WMPNetworkSvc", "dmwappushservice", "RemoteAccess", "CldFlt", "TrkWks", "SSDPSRV", "WpcMonSvc", "stisvc",
             "BcastDVRUserService", "diagsvc"]
    for name in names:
        need(name in disabled, f"service '{name}' is no longer disabled")
    wide = lambda n: len(n) * 10.6 + 26
    rows, row = [], []
    for name in names:
        if sum(wide(n) + 10 for n in row + [name]) > 586:
            rows.append(row)
            row = []
        row.append(name)
    rows.append(row)
    body, i = "", 0
    for r, row in enumerate(rows):
        x, spare = 32, (576 - 10 * (len(row) - 1) - sum(map(wide, row))) / len(row)
        for name in row:
            w = wide(name) + spare
            body += f'<g class="s" style="animation-delay:{i * .09:.2f}s"><rect x="{x:.0f}" y="{34 + r * 57}" width="{w:.0f}" height="42" rx="8"/>{text(round(x + w / 2), 62 + r * 57, name, "", "middle")}</g>\n'
            x, i = x + w + 10, i + 1
    off, lit = f"fill:{c['chip']};stroke:{c['line']}", f"fill:{c['lit']};stroke:{c['accent']}"
    css = f".s rect{{{off}}}.s text{{fill:{c['dim']}}}.s *{{animation-delay:inherit!important}}\n"
    for part, a, b in (("rect", off, lit), ("text", f"fill:{c['dim']}", f"fill:{c['littext']}")):
        css += frames(f"x{part}", 9, {(0, 42): a, (48, 66): b, (72, 100): a}).replace(f".x{part}{{", f".s {part}{{", 1)
    return body, css


def mouse(c):
    """One hand speed, two cursors. An illustration, not a measurement."""
    need(re.search(r"value: 'MouseSpeed', type: REG_SZ, data: '0'", TASKS), "mouse acceleration is no longer turned off")
    import math

    def curve(x):
        point = lambda t, a, b, d, e: (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * d + t ** 3 * e
        low, high = 0.0, 1.0
        for _ in range(40):
            mid = (low + high) / 2
            low, high = (mid, high) if point(mid, 70, 240, 330, 400) < x else (low, mid)
        return point(low, 280, 262, 210, 40)

    line = lambda x: 280 - (x - 70) * 218 / 490
    guide, slow, straight = {}, {}, {}
    for k in range(25):
        x = 70 + 160 * (1 - math.cos(2 * math.pi * k / 24))
        p = round(k * 100 / 24, 1)
        guide[p], slow[p], straight[p] = f"transform:translateX({x:.1f}px)", at(f"{x:.1f}", f"{curve(x):.1f}"), at(f"{x:.1f}", f"{line(x):.1f}")
    body = f"""<path d="M70 38V280H600" fill="none" stroke="{c['line']}" stroke-width="2"/>
<path d="M70 280C240 262 330 210 400 40" fill="none" stroke="{c['dim']}" stroke-width="3" stroke-dasharray="7 8"/>
<path d="M70 280L560 62" stroke="{c['accent']}" stroke-width="5" stroke-linecap="round"/>
<path class="g" d="M0 40V280" stroke="{c['text']}" stroke-opacity=".28" stroke-width="2"/><circle class="o" r="8" fill="{c['dim']}"/><circle class="y" r="9" fill="{c['accent']}" stroke="{c['panel']}" stroke-width="2"/>
{text(330, 92, "Windows default", "dim", "end")}{text(452, 172, "SynergyOS", "a")}{text(600, 314, "hand speed", "dim", "end")}
<text transform="translate(48 40) rotate(-90)" text-anchor="end" class="dim">cursor speed</text>"""
    css = f".a{{fill:{c['accent']}}}.g{{transform:translateX(230px)}}.o{{{at(230, round(curve(230), 1))}}}.y{{{at(230, round(line(230), 1))}}}\n"
    return body, css + frames("g", 6, guide, "linear") + frames("o", 6, slow, "linear") + frames("y", 6, straight, "linear")


def privacy(c):
    """Settings go from on to off."""
    rows = [("Diagnostic data", "AllowTelemetry", 0), ("Advertising ID", "DisabledByGroupPolicy", 1), ("Recall", "DisableAIDataAnalysis", 1),
            ("Web results in Start search", "DisableWebSearch", 1), ("Location", "DisableLocation", 1)]
    body = ""
    css = f".n{{opacity:0;fill:{c['accent']}}}.k{{fill:{c['track']};stroke:{c['dim']}}}.o{{fill:{c['knob']}}}\n"
    for i, (label, value, data) in enumerate(rows, 1):
        need(re.search(rf"value: '{value}', type: REG_DWORD, data: '{data}'", TASKS), f"'{value}' is no longer {data}")
        y, start = 2 + i * 58, 56 + i * 5
        body += text(40, y, label) + text(516, y, "Off", f"dim f{i}", "end") + text(516, y, "On", f"n n{i}", "end")
        body += f'<rect class="k k{i}" x="536" y="{y - 23}" width="62" height="32" rx="16" stroke-width="2"/><circle class="o o{i}" cx="553" cy="{y - 7}" r="9"/>'
        body += f'<path d="M40 {y + 23}H600" stroke="{c["soft"]}"/>\n' if i < 5 else ""
        for name, off, on in ((f"f{i}", "opacity:1", "opacity:0"), (f"n{i}", "opacity:0", "opacity:1"),
                              (f"k{i}", f"fill:{c['track']};stroke:{c['dim']}", f"fill:{c['on']};stroke:{c['on']}"),
                              (f"o{i}", f"transform:none;fill:{c['knob']}", "transform:translateX(28px);fill:#fff")):
            css += frames(name, 10, {(0, 47): off, (50, start): on, (start + 2.5, 100): off})
    return body, css


def desktop(c):
    """End task closes a game from the taskbar."""
    need("value: 'TaskbarEndTask', type: REG_DWORD, data: '1'" in TASKS, "End task is no longer added")
    body = f"""<rect y="282" width="640" height="58" fill="{c['panel']}"/><path d="M0 282H640" stroke="{c['line']}"/>
<path d="M34 298h11v11H34zM48 298h11v11H48zM34 312h11v11H34zM48 312h11v11H48z" fill="{c['accent']}"/><rect x="88" y="298" width="25" height="25" rx="6" fill="{c['app']}"/><rect x="142" y="298" width="25" height="25" rx="6" fill="{c['app']}"/>
<g class="a"><rect x="196" y="298" width="25" height="25" rx="6" fill="{c['text']}"/><rect x="198" y="330" width="21" height="4" rx="2" fill="{c['accent']}"/></g>
<g class="m"><rect x="120" y="40" width="330" height="226" rx="12" fill="{c['panel']}" stroke="{c['line']}"/>{text(150, 82, "Game.exe")}<path d="M134 100H436" stroke="{c['line']}"/>
{text(150, 136, "Pin to taskbar")}<rect class="h" x="130" y="154" width="310" height="44" rx="7" fill="{c['lit']}"/>{text(150, 183, "End task")}{text(150, 236, "Close window")}</g>
<circle class="p" r="16" fill="none" stroke="{c['text']}" stroke-width="2"/>{pointer()}"""
    item, taskbar = at(330, 170), at(208, 308)
    css = f".c{{{item}}}.p{{opacity:0}}\n"
    css += frames("c", 10, {(0, 50): item, (62, 68): taskbar, (80, 100): item})
    css += frames("m", 10, {(0, 30): "opacity:1", (32, 65): "opacity:0", (67, 100): "opacity:1"})
    css += frames("h", 10, {(0, 30): "opacity:1", (31, 76): "opacity:0", (78, 100): "opacity:1"})
    css += frames("a", 10, {(0, 32): "opacity:1", (35, 46): "opacity:0", (50, 100): "opacity:1"})
    css += frames("p", 10, {(0, 27.9): f"opacity:0;{item} scale(.3)", 28: f"opacity:1;{item} scale(.3)", 32: f"opacity:0;{item} scale(1.2)",
                            (32.1, 63.9): f"opacity:0;{taskbar} scale(.3)", 64: f"opacity:1;{taskbar} scale(.3)", (68, 100): f"opacity:0;{taskbar} scale(1.2)"})
    return body, css


def choices(c):
    """The pointer passes the risky options and leaves them unticked."""
    security, uac = page_with("disable-defender"), page_with("enable-uac")
    rows = security["rows"] + [r for r in page_with("disable-vbs")["rows"] if r[0] == "disable-vbs"]
    need(len(rows) == 3 and not any(r[2] for r in rows), "the security options or their defaults changed")
    need([r[0] for r in uac["rows"] if r[2]] == ["enable-uac"], "UAC is no longer on by default")
    body = text(40, 52, security["top"], "b") + f'<path d="M40 74H600" stroke="{c["line"]}"/>'
    css = f".v{{opacity:0}}.c{{{at(330, 252)}}}\n"
    for i, row in enumerate(rows):
        y = 94 + i * 46
        body += f'<rect class="v v{i}" x="28" y="{y - 7}" width="584" height="40" rx="8" fill="{c["select"]}"/>' + option_row(c, 40, y, row[1], False)
        css += visible(f"v{i}", 10, 27 + i * 15, 39 + i * 15)
    body += f'<path d="M40 236H600" stroke="{c["line"]}"/>'
    for i, row in enumerate(uac["rows"]):
        body += option_row(c, 40, 250 + i * 40, row[1], row[2], radio=True)
    stops = {(0, 20): at(330, 252)}
    for i in range(3):
        stops[(29 + i * 15, 39 + i * 15)] = at(560, 100 + i * 46)
    stops[(82, 100)] = at(330, 252)
    return body + pointer(), css + frames("c", 10, stops)


def sos(c):
    """Walks through the SOS folder on the desktop."""
    folders = ["Bluetooth", "Print", "UAC", "VBS", "Wi-Fi", "Xbox"]
    body = f"""<rect x="28" y="24" width="584" height="292" rx="12" fill="{c['panel']}" stroke="{c['line']}"/>
<text x="52" y="58"><tspan class="dim">SOS  ›</tspan>  {SOS.name}</text><path d="M28 76H612M224 76V316" stroke="{c['line']}"/>
<rect class="e" x="38" y="82" width="176" height="36" rx="7" fill="{c['select']}"/>"""
    css = ".q{opacity:0}.q1{opacity:1}.e{transform:translateY(38px)}\n"
    slot, moves = 100 / len(folders), {}
    for i, folder in enumerate(folders):
        files = sorted((p.name for p in (SOS / folder).glob("*.bat")), key=lambda n: not n.startswith("Enable"))
        need(len(files) == 2, f"SOS folder '{folder}' no longer has two scripts")
        y = 88 + i * 38
        body += f'<path d="M50 {y + 4}a4 4 0 0 1 4-4h8l5 4h13a4 4 0 0 1 4 4v12a4 4 0 0 1-4 4H54a4 4 0 0 1-4-4z" fill="{c["icon"]}"/>' + text(98, y + 19, folder)
        pane = ""
        for j, name in enumerate(files):
            top = 98 + j * 50
            pane += f'<rect x="246" y="{top}" width="22" height="27" rx="4" fill="{c["track"]}" stroke="{c["dim"]}" stroke-width="2"/><path d="M252 {top + 9}h10M252 {top + 16}h7" stroke="{c["dim"]}" stroke-width="2"/>' + text(282, top + 21, name)
        body += f'<g class="q q{i}">{pane}</g>\n'
        css += visible(f"q{i}", 15, i * slot, (i + 1) * slot - 1, 1)
        moves[(round(i * slot, 1), round((i + 1) * slot - 3, 1))] = f"transform:translateY({i * 38}px)"
    moves[100] = "transform:none"
    return body, css + frames("e", 15, moves)


def banner():
    """The SynergyOS wallpaper, cropped around its wordmark, with light gliding along the chrome."""
    from PIL import Image, ImageChops

    wallpaper = Image.open(ROOT / "src/Executables/Windows/Web/Wallpaper/sos.png").convert("RGB")
    w, h = wallpaper.size
    top = int(h * .232)
    crop = wallpaper.crop((0, top, w, top + int(w * .36))).resize((1800, 648), Image.LANCZOS)
    # Light version: flip only the lightness, so the chrome keeps its cool tint.
    bands = crop.split()
    high = ImageChops.lighter(ImageChops.lighter(bands[0], bands[1]), bands[2])
    low = ImageChops.darker(ImageChops.darker(bands[0], bands[1]), bands[2])
    flipped = Image.merge("RGB", [ImageChops.add(ImageChops.subtract(b, low), ImageChops.invert(high)) for b in bands])
    for theme, picture in (("dark", crop), ("light", flipped)):
        data = io.BytesIO()
        picture.save(data, "WEBP", quality=84, method=6)
        image = base64.b64encode(data.getvalue()).decode()
        glow = "#fff" if theme == "dark" else "#7fb6f2"
        # The picture masks the light, so only the chrome lines catch it. The light version masks with the dark lines.
        mask = "" if theme == "dark" else ' filter="url(#n)"'
        svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1800 648" role="img" aria-label="SynergyOS">
<title>SynergyOS</title>
<defs><linearGradient id="g"><stop offset="0" stop-color="{glow}" stop-opacity="0"/><stop offset=".5" stop-color="{glow}" stop-opacity=".9"/><stop offset="1" stop-color="{glow}" stop-opacity="0"/></linearGradient>
<filter id="n" color-interpolation-filters="sRGB"><feColorMatrix values="-1 0 0 0 1 0 -1 0 0 1 0 0 -1 0 1 0 0 0 1 0"/></filter>
<clipPath id="r"><rect width="1800" height="648" rx="36"/></clipPath><image id="i" width="1800" height="648" href="data:image/webp;base64,{image}"/><mask id="m"><use href="#i"{mask}/></mask></defs>
<style>.l{{transform:translateX(-1100px) skewX(-24deg)}}{frames("l", 9, {(0, 12): "transform:translateX(-1100px) skewX(-24deg)", (78, 100): "transform:translateX(2300px) skewX(-24deg)"}).strip()}@media (prefers-reduced-motion:reduce){{*{{animation:none!important}}}}</style>
<g clip-path="url(#r)"><use href="#i"/><g mask="url(#m)"><rect class="l" width="760" height="648" fill="url(#g)"/></g></g>
</svg>
"""
        (OUT / f"banner-{theme}.svg").write_text(svg, encoding="utf-8", newline="\n")
    print("drew banner")


if __name__ == "__main__":
    save("install", "SynergyOS setup: choosing a browser, tweaks and security options, then applying them", install, (1280, 480), 25)
    save("services", "Background services that SynergyOS turns off", services)
    save("mouse", "Cursor speed follows hand speed in a straight line", mouse)
    save("privacy", "Privacy settings switched off", privacy)
    save("desktop", "Taskbar menu with an End task entry", desktop)
    save("choices", "Setup options that lower security, all unticked", choices, font=19)
    save("sos", "The SOS folder with scripts that switch features on and off", sos, font=19)
    if "--banner" in sys.argv[1:]:
        banner()
