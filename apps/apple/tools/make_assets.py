#!/usr/bin/env python3
"""Generate Shared/Assets.xcassets (colour tokens and app icons) from the design tokens.

    python3 apps/apple/tools/make_assets.py

Deterministic; needs numpy and Pillow. The tokens here are the source of truth for
DESIGN.md's colour table: change them here, rerun, and update the table.
"""
import json, os, shutil
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Shared", "Assets.xcassets")

# name: (light, dark) — sRGB hex
TOKENS = {
    "EMTBackground": ("#F6F2EA", "#0B1220"),  # paper / night ink
    "EMTSurface":    ("#FFFFFF", "#141C2E"),
    "EMTPrimary":    ("#10182B", "#F2EEE6"),
    "EMTSecondary":  ("#4E586C", "#A3ACBD"),
    "EMTTertiary":   ("#5F6880", "#7C879C"),
    "EMTSun":        ("#AD4E08", "#FFB23E"),  # the point, and the elapsed part of the day line
    "EMTTrack":      ("#DDD6C8", "#2A3550"),  # the rest of the day line
    "AccentColor":   ("#AD4E08", "#FFB23E"),
}
INFO = {"author": "xcode", "version": 1}


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def luminance(h):
    def f(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = rgb(h)
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def write_json(path, value):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(value, f, indent=2)
        f.write("\n")


def colour(h):
    r, g, b = rgb(h)
    return {"color-space": "srgb",
            "components": {"red": f"0x{r:02X}", "green": f"0x{g:02X}", "blue": f"0x{b:02X}", "alpha": "1.000"}}


def colorsets():
    for name, (light, dark) in TOKENS.items():
        write_json(os.path.join(OUT, f"{name}.colorset", "Contents.json"), {
            "colors": [
                {"idiom": "universal", "color": colour(light)},
                {"idiom": "universal", "color": colour(dark),
                 "appearances": [{"appearance": "luminosity", "value": "dark"}]},
            ],
            "info": INFO,
        })


def smooth(distance, pixel):
    """Coverage of a shape from its signed distance (negative inside), antialiased over one pixel."""
    return np.clip(0.5 - distance / pixel, 0, 1)


def icon(size, mac=False):
    """The mark: the day line on night ink, filled to .534, with the point above it at the reading."""
    ink, sun, track = (np.array(rgb(TOKENS[k][1]), float) for k in ("EMTBackground", "EMTSun", "EMTTrack"))
    y, x = np.mgrid[0:size, 0:size]
    u = (x + 0.5) / size  # 0..1 across
    v = (y + 0.5) / size
    px = 1.0 / size
    img = np.zeros((size, size, 4))
    img[..., :3] = ink
    img[..., 3] = 1
    # geometry in unit coordinates
    inset = 0.10 if mac else 0.0  # macOS icons sit inside the canvas with a margin
    scale = 1 - 2 * inset
    def U(t):
        return inset + t * scale
    left, right, mid = U(0.17), U(0.83), U(0.66)
    half = 0.020 * scale  # half thickness of the line
    reading = 0.534
    px_pt = left + (right - left) * reading

    def capsule(x0, x1):
        cx = np.clip(u, x0, x1)
        return np.hypot(u - cx, v - mid) - half

    def blend(colour, coverage):
        img[..., :3] = img[..., :3] * (1 - coverage[..., None]) + colour * coverage[..., None]

    blend(track, smooth(capsule(left, right), px))
    blend(sun, smooth(capsule(left, px_pt), px))
    # the point rests just above the line, at the reading: a full stop, and a sun over the horizon
    radius = 0.135 * scale
    centre_v = mid - half - 0.045 * scale - radius
    blend(sun, smooth(np.hypot(u - px_pt, v - centre_v) - radius, px))
    if mac:
        # rounded-rectangle mask (corner radius 22.5 % of the tile)
        r = 0.225 * scale
        qx = np.abs(u - 0.5) - (scale / 2 - r)
        qy = np.abs(v - 0.5) - (scale / 2 - r)
        d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r
        img[..., 3] = smooth(d, px)
    out = np.zeros_like(img)
    out[..., :3] = np.clip(np.round(img[..., :3]), 0, 255)
    out[..., 3] = np.clip(np.round(img[..., 3] * 255), 0, 255)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def appicon():
    base = os.path.join(OUT, "AppIcon.appiconset")
    os.makedirs(base, exist_ok=True)
    images = []
    icon(1024).convert("RGB").save(os.path.join(base, "icon-1024.png"))
    images.append({"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"})
    images.append({"filename": "icon-1024.png", "idiom": "universal", "platform": "watchos", "size": "1024x1024"})
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            pixels = points * scale
            name = f"mac-{pixels}.png"
            path = os.path.join(base, name)
            if not os.path.exists(path):
                icon(pixels, mac=True).save(path)
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}"})
    write_json(os.path.join(base, "Contents.json"), {"images": images, "info": INFO})


if __name__ == "__main__":
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    write_json(os.path.join(OUT, "Contents.json"), {"info": INFO})
    colorsets()
    appicon()
    for mode, i in (("light", 0), ("dark", 1)):
        bg = TOKENS["EMTBackground"][i]
        for name in ("EMTPrimary", "EMTSecondary", "EMTTertiary", "EMTSun", "EMTTrack"):
            print(f"{mode:5} {name:13} {TOKENS[name][i]} contrast on background {contrast(TOKENS[name][i], bg):5.2f}"
                  f"  on surface {contrast(TOKENS[name][i], TOKENS['EMTSurface'][i]):5.2f}")
