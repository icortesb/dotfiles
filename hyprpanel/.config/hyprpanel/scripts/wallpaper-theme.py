#!/usr/bin/env python3
"""Recolour the desktop from a wallpaper (HyprPanel, kitty, Hyprland, walker, nvim, picker).

  wallpaper-theme.py IMAGE   derive the palette from IMAGE and apply it
  wallpaper-theme.py nord    back to the static themes, and stay there
  wallpaper-theme.py auto    follow the wallpaper again

matugen finds the dominant colour; only its hue (and how vivid it is) is used.
Backgrounds stay dark grey whatever the wallpaper, so text always reads.
Everything generated lives in ~/.local/state/wallpaper-theme (plus HyprPanel's
git-ignored modules.scss); the tracked configs keep Nord as the fallback.
"""
import fcntl, json, math, os, subprocess, sys, tempfile, time
from pathlib import Path

HOME = Path.home()
PANEL = HOME / ".config/hyprpanel"
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "wallpaper-theme"
OFF = STATE / "off"
MATUGEN_FALLBACK = "#4285f4"  # what matugen answers when the image has no colour


def to_oklch(hexa):
    r, g, b = (
        c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        for c in (int(hexa[i : i + 2], 16) / 255 for i in (1, 3, 5))
    )
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return math.hypot(a, b), math.atan2(b, a)


def to_hex(L, C, h):
    """OKLCH -> #rrggbb, lowering chroma until the colour fits in sRGB."""
    while True:
        a, b = C * math.cos(h), C * math.sin(h)
        l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
        m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
        s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
        rgb = (
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
        )
        if C <= 0 or all(-0.0005 <= c <= 1.0005 for c in rgb):
            break
        C = max(0, C - 0.004)
    out = "#"
    for c in rgb:
        c = min(1, max(0, c))
        out += "%02x" % round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055))
    return out


def source_color(image):
    with tempfile.TemporaryDirectory() as tmp:
        small = f"{tmp}/wp.png"
        subprocess.run(["magick", f"{image}[0]", "-resize", "400x400>", small], check=True)
        out = subprocess.run(
            ["matugen", "image", small, "-m", "dark", "--dry-run", "-j", "hex", "--prefer", "saturation"],
            check=True, capture_output=True, text=True,
        ).stdout
    return json.loads(out)["colors"]["source_color"]["dark"]["color"].lower()


def palette(src):
    chroma, h = to_oklch(src)
    gray = src == MATUGEN_FALLBACK or chroma < 0.02
    tint = 0 if gray else 1
    accent = 0 if gray else min(0.17, max(0.08, chroma * 1.3))
    return {
        "bg": to_hex(0.25, 0.010 * tint, h),
        "surface": to_hex(0.33, 0.014 * tint, h),
        "overlay": to_hex(0.39, 0.018 * tint, h),
        "dim": to_hex(0.56, 0.020 * tint, h),
        "muted": to_hex(0.68, 0.020 * tint, h),
        "fg": to_hex(0.91, 0.012 * tint, h),
        "accent": to_hex(0.72, accent, h),
        "accent2": to_hex(0.68, accent * 0.75, h),
        # nvim only: enough steps for syntax to stay readable in one hue
        "accent_soft": to_hex(0.83, accent * 0.45, h),
        "accent_dim": to_hex(0.55, accent * 0.6, h),
    }


def scaled(hexa, k):
    return "#" + "".join("%02x" % round(int(hexa[i : i + 2], 16) * k) for i in (1, 3, 5))


def panel_scss(p):
    """Nord -> palette over config.base.json, then the stylesheet once more.

    HyprPanel appends modules.scss to its own stylesheet, so the second copy
    wins. Editing config.json instead would run sass once per changed colour.
    """
    nord = {
        "#21252b": p["bg"], "#2e3440": p["bg"], "#3b4252": p["surface"],
        "#434c53": p["overlay"], "#434c5e": p["overlay"], "#4c566a": p["dim"], "#6272a4": p["muted"],
        "#d8dee9": p["fg"], "#8fbcbb": p["accent"], "#88c0d0": p["accent"], "#89dbeb": p["accent"],
        "#caa6f7": p["accent"], "#81a1c1": p["accent2"], "#5e81ac": p["accent2"],
        "#ffffff": p["accent"],  # underline of the active workspace
    }
    lines = []
    for key, value in json.loads((PANEL / "config.base.json").read_text()).items():
        if key.startswith("theme.") and isinstance(value, str) and value.lower() in nord:
            lines.append(f"${key[6:].replace('.', '-')}: {nord[value.lower()]};")
    # custom modules have no colour option in HyprPanel: they get its default white
    custom = [k.removeprefix("custom/") for k in json.loads((PANEL / "modules.base.json").read_text())]
    rules = ",\n".join(f".bar-button-{part}.cmodule-{m}" for m in custom for part in ("label", "icon"))
    return (
        "// generated by scripts/wallpaper-theme.py\n" + "\n".join(lines)
        + "\n@import 'main.scss';\n" + f"{rules} {{ color: {p['accent']}; }}\n"
    )


def kitty_conf(p):
    # red/green/yellow/blue/magenta/cyan keep their meaning (git, errors, ls)
    colors = {
        "foreground": p["fg"], "background": p["bg"],
        "color0": p["surface"], "color8": p["dim"], "color1": "#f0616a", "color9": "#f0616a",
        "color7": p["fg"], "color15": "#ffffff",
        "cursor": p["accent"], "cursor_text_color": p["bg"],
        "selection_foreground": p["fg"], "selection_background": p["overlay"],
        "active_border_color": p["accent"], "inactive_border_color": p["surface"],
        "active_tab_background": p["accent"], "active_tab_foreground": p["bg"],
        "inactive_tab_background": p["surface"], "inactive_tab_foreground": p["muted"],
        "tab_bar_margin_color": p["bg"], "url_color": p["accent"],
    }
    return "".join(f"{k} {v}\n" for k, v in colors.items())


def hypr_lua(active, inactive):
    return (
        "hl.config({ general = { col = { "
        f'active_border = "rgba({active[1:]}ee)", inactive_border = "rgba({inactive[1:]}dd)"'
        " } } })\n"
    )


def walker_css(p):
    names = {
        "window_bg_color": p["bg"], "surface": p["surface"], "overlay": p["overlay"],
        "accent": p["accent"], "accent2": p["accent2"], "theme_fg_color": p["fg"], "muted": p["muted"],
    }
    return "".join(f"@define-color {k} {v};\n" for k, v in names.items())


def write(path, text):
    # in place, not rename: HyprPanel, nvim and the picker watch these files
    if not path.exists() or path.read_text() != text:
        path.write_text(text)
        return True
    return False


def quiet(*cmd):
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        pass


def apply(p):
    """p is a palette, or None for the static themes."""
    write(PANEL / "modules.scss", panel_scss(p) if p else "")
    write(STATE / "kitty.conf", kitty_conf(p) if p else "")
    walker_changed = write(STATE / "walker.css", walker_css(p) if p else "")
    write(STATE / "palette.json", json.dumps(p or {}, indent=2) + "\n")
    write(STATE / "hypr.lua", hypr_lua(p["accent"], p["surface"]) if p else "")

    quiet("hyprctl", "eval", hypr_lua(p["accent"], p["surface"]) if p else hypr_lua("#88c0d0", "#3b4252"))
    quiet("pkill", "-USR1", "-x", "kitty")  # kitty: reload config
    if walker_changed and subprocess.run(["pkill", "-f", "^walker --gapplication-service"]).returncode == 0:
        # walker only reads its css at startup
        time.sleep(0.3)
        subprocess.Popen(["walker", "--gapplication-service"], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    if len(sys.argv) != 2 or sys.argv[1] in ("-h", "--help"):
        sys.exit(__doc__)
    arg = sys.argv[1]
    STATE.mkdir(parents=True, exist_ok=True)
    lock = open(STATE / "lock", "w")
    fcntl.flock(lock, fcntl.LOCK_EX)  # quick wallpaper changes: one at a time

    if arg == "nord":
        OFF.touch()
        return apply(None)
    if arg == "auto":
        OFF.unlink(missing_ok=True)
        arg = str(HOME / ".config/background")  # HyprPanel's copy of the current one
    if OFF.exists():
        return
    apply(palette(source_color(arg)))


main()
