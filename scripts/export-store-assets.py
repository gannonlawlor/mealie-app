#!/usr/bin/env python3
"""Generate publication-ready Apple App Store and Google Play Store visual assets.

Outputs opaque (alpha-stripped), exact-dimension PNGs under:
  - docs/store/app-store/
      app-icon-1024x1024.png
      iphone-6.9/01..06.png   (1320 x 2868)
      ipad-13/01..03.png      (2064 x 2752)
  - docs/store/google-play/
      app-icon-512x512.png
      feature-graphic-1024x500.png
      phone/01..06.png        (1080 x 1920)
      tablet-10inch/01..03.png (1920 x 1200)
"""

from __future__ import annotations

import base64
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def b64_png(path: Path) -> str:
    return "data:image/png;base64," + base64.b64encode(path.read_bytes()).decode("ascii")


def b64_git_or_file(rel: str, fallback: Path | None = None) -> str:
    """Load raw unframed screenshot from git commit 58a01a0 (before README framing) if available."""
    try:
        data = subprocess.check_output(
            ["git", "show", f"58a01a0:{rel}"],
            cwd=ROOT,
            stderr=subprocess.DEVNULL,
        )
        return "data:image/png;base64," + base64.b64encode(data).decode("ascii")
    except subprocess.CalledProcessError:
        p = fallback or (ROOT / rel)
        return b64_png(p)


def chrome_render(html: str, out_png: Path, width: int, height: int) -> None:
    html_path = out_png.with_suffix(".html")
    html_path.write_text(html, encoding="utf-8")
    subprocess.run(
        [
            CHROME,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            f"--window-size={width},{height}",
            f"--screenshot={out_png}",
            html_path.as_uri(),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


SWIFT_OPAQUE_TOOL = r"""
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Job: Decodable {
    let src: String
    let dst: String
    let width: Int
    let height: Int
}

let args = CommandLine.arguments
let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
let jobs = try JSONDecoder().decode([Job].self, from: data)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

for job in jobs {
    let srcURL = URL(fileURLWithPath: job.src)
    let dstURL = URL(fileURLWithPath: job.dst)
    try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    guard let src = CGImageSourceCreateWithURL(srcURL as CFURL, nil),
          let cgImg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fputs("Failed to read \(job.src)\n", stderr)
        exit(1)
    }

    guard let ctx = CGContext(
        data: nil,
        width: job.width,
        height: job.height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        fputs("Failed to create context for \(job.dst)\n", stderr)
        exit(1)
    }
    ctx.interpolationQuality = .high
    ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: job.width, height: job.height))

    guard let outImg = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(dstURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to write \(job.dst)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, outImg, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Finalize failed for \(job.dst)\n", stderr)
        exit(1)
    }
}
"""


BASE_CSS = """
  * { margin: 0; padding: 0; box-sizing: border-box; }
  body {
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, sans-serif;
    -webkit-font-smoothing: antialiased;
    overflow: hidden;
  }
  .phone-shell {
    position: relative;
    background: linear-gradient(155deg, #2D2A29 0%, #171514 55%, #2B2624 100%);
    box-shadow:
      0 48px 96px -20px rgba(24, 14, 8, 0.36),
      0 18px 36px -12px rgba(24, 14, 8, 0.22),
      inset 0 0 0 2.5px rgba(255, 255, 255, 0.16),
      inset 0 2px 0 rgba(255, 255, 255, 0.24);
  }
  .phone-screen {
    position: relative;
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: #FFFFFF;
  }
  .phone-screen img {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: cover;
    object-position: top center;
  }
  .dynamic-island {
    position: absolute;
    top: 2.2%;
    left: 50%;
    transform: translateX(-50%);
    width: 26%;
    height: 3.1%;
    border-radius: 999px;
    background: #0B0B0C;
  }
  .punch-hole {
    position: absolute;
    top: 1.5%;
    left: 50%;
    transform: translateX(-50%);
    width: 3.8%;
    aspect-ratio: 1;
    border-radius: 50%;
    background: #0F0F10;
  }
  .ios-status {
    position: absolute;
    top: 0; left: 0; right: 0;
    height: 6.2%;
    padding: 0 7%;
    display: flex;
    justify-content: space-between;
    align-items: center;
    pointer-events: none;
  }
  .android-status {
    position: absolute;
    top: 0; left: 0; right: 0;
    height: 4.5%;
    padding: 0 6%;
    display: flex;
    justify-content: space-between;
    align-items: center;
    pointer-events: none;
  }
"""


def phone_html(
    img_uri: str,
    platform: str,
    *,
    width: int,
    height: int,
    add_status_bar: bool = False,
    style: str = "",
) -> str:
    is_ios = platform == "ios"
    outer_r = round(width * (0.155 if is_ios else 0.10))
    bezel = max(12, round(width * 0.032))
    inner_r = max(16, outer_r - bezel)
    notch = '<div class="dynamic-island"></div>' if is_ios else '<div class="punch-hole"></div>'

    time_px = max(14, round(width * 0.042))
    status = ""
    if add_status_bar and is_ios:
        status = f"""
        <div class="ios-status">
          <span style="font-size:{time_px}px;font-weight:600;color:#111;">9:41</span>
          <span style="display:flex;align-items:center;gap:{round(time_px*0.35)}px;">
            <svg width="{round(time_px*1.15)}" height="{round(time_px*0.85)}" viewBox="0 0 18 13" fill="#111"><path d="M9 9.8a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3zm-3.6-2.4a5.5 5.5 0 0 1 7.2 0l-1.2 1.3a3.8 3.8 0 0 0-4.8 0L5.4 7.4zm-2.8-2.8a9.5 9.5 0 0 1 12.8 0l-1.2 1.3a7.8 7.8 0 0 0-10.4 0L2.6 4.6z"/></svg>
            <svg width="{round(time_px*1.65)}" height="{round(time_px*0.85)}" viewBox="0 0 26 13" fill="none"><rect x="0.75" y="1.25" width="21" height="10.5" rx="3" stroke="#111" stroke-opacity="0.35" stroke-width="1.4"/><rect x="2.5" y="3" width="17.5" height="7" rx="1.6" fill="#111"/><path d="M23.5 4.6v3.8a1.6 1.6 0 0 0 0-3.8z" fill="#111" fill-opacity="0.4"/></svg>
          </span>
        </div>"""
    elif add_status_bar and not is_ios:
        status = f"""
        <div class="android-status">
          <span style="font-size:{round(time_px*0.9)}px;font-weight:500;color:#333;">9:41</span>
          <svg width="{round(time_px*0.65)}" height="{round(time_px*0.95)}" viewBox="0 0 10 15" fill="#444"><rect x="3" y="0.5" width="4" height="1.8" rx="0.6"/><rect x="1.2" y="2.5" width="7.6" height="11.5" rx="1.4"/></svg>
        </div>"""

    screen_pad = f"padding-top:{round(height*0.042)}px;background:#FDF7FD;" if (add_status_bar and not is_ios) else ""
    return f"""
    <div class="phone-shell" style="width:{width}px;height:{height}px;border-radius:{outer_r}px;padding:{bezel}px;{style}">
      <div class="phone-screen" style="border-radius:{inner_r}px;{screen_pad}">
        <img src="{img_uri}" alt="" />
        {status}
        {notch}
      </div>
    </div>"""


THEMES = {
    "warm_cream": {
        "bg": "radial-gradient(circle at 20% 10%, rgba(255,140,66,0.18), transparent 46%), radial-gradient(circle at 85% 90%, rgba(236,90,31,0.14), transparent 50%), linear-gradient(165deg, #FDF9F3 0%, #F2E6D8 100%)",
        "eyebrow_bg": "rgba(236, 90, 31, 0.12)",
        "eyebrow_fg": "#C44318",
        "title": "#231914",
        "sub": "#635147",
    },
    "flame": {
        "bg": "radial-gradient(circle at 82% 16%, rgba(255,214,153,0.28), transparent 46%), linear-gradient(165deg, #F47A2A 0%, #C93F17 100%)",
        "eyebrow_bg": "rgba(255, 255, 255, 0.20)",
        "eyebrow_fg": "#FFF9F2",
        "title": "#FFFFFF",
        "sub": "rgba(255, 245, 235, 0.88)",
    },
    "sage": {
        "bg": "radial-gradient(circle at 18% 14%, rgba(124,196,130,0.22), transparent 48%), linear-gradient(165deg, #F6FAF5 0%, #E3EDE1 100%)",
        "eyebrow_bg": "rgba(53, 115, 64, 0.12)",
        "eyebrow_fg": "#2C6336",
        "title": "#18281C",
        "sub": "#4C6150",
    },
    "obsidian": {
        "bg": "radial-gradient(circle at 50% 18%, rgba(255,146,72,0.20), transparent 50%), linear-gradient(165deg, #241F1D 0%, #12100F 100%)",
        "eyebrow_bg": "rgba(255, 152, 82, 0.18)",
        "eyebrow_fg": "#FFAC6B",
        "title": "#FFF9F2",
        "sub": "rgba(255, 240, 224, 0.76)",
    },
}


def render_portrait_slide(
    *,
    width: int,
    height: int,
    platform: str,
    theme_key: str,
    eyebrow: str,
    headline: str,
    subhead: str,
    img_uri: str,
    add_status_bar: bool = False,
    icon_strip_uris: list[str] | None = None,
) -> str:
    t = THEMES[theme_key]
    scale = width / 1320.0
    pad_x = round(92 * scale)
    pad_top = round(130 * scale)
    eyebrow_px = round(34 * scale)
    head_px = round(102 * scale)
    sub_px = round(42 * scale)

    # Fit phone nicely in lower ~70% of canvas (slightly cropped at bottom edge like Apple Store showcase)
    if platform == "ios":
        phone_w = round(width * 0.78)
        phone_h = round(phone_w * 2.12)
    else:
        phone_w = round(width * 0.72)
        phone_h = round(phone_w * 2.15)

    extra_icons = ""
    if icon_strip_uris:
        sz = round(112 * scale)
        rad = round(26 * scale)
        gap = round(28 * scale)
        imgs = "".join(
            f'<img src="{u}" style="width:{sz}px;height:{sz}px;border-radius:{rad}px;box-shadow:0 12px 24px rgba(0,0,0,0.35);" />'
            for u in icon_strip_uris
        )
        extra_icons = f'<div style="display:flex;justify-content:center;gap:{gap}px;margin-top:{round(42*scale)}px;">{imgs}</div>'
        phone_w = round(phone_w * 0.90)
        phone_h = round(phone_h * 0.90)

    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
    {BASE_CSS}
    html, body {{
      width: {width}px;
      height: {height}px;
      background: {t['bg']};
      display: flex;
      flex-direction: column;
      align-items: center;
    }}
    .header {{
      width: 100%;
      padding: {pad_top}px {pad_x}px {round(54*scale)}px;
      text-align: center;
      display: flex;
      flex-direction: column;
      align-items: center;
    }}
    .eyebrow {{
      display: inline-block;
      font-size: {eyebrow_px}px;
      font-weight: 700;
      letter-spacing: 0.04em;
      text-transform: uppercase;
      color: {t['eyebrow_fg']};
      background: {t['eyebrow_bg']};
      padding: {round(12*scale)}px {round(28*scale)}px;
      border-radius: 999px;
      margin-bottom: {round(32*scale)}px;
    }}
    h1 {{
      font-size: {head_px}px;
      line-height: 1.06;
      font-weight: 800;
      letter-spacing: -0.03em;
      color: {t['title']};
      max-width: 96%;
    }}
    .sub {{
      margin-top: {round(26*scale)}px;
      font-size: {sub_px}px;
      line-height: 1.35;
      font-weight: 500;
      color: {t['sub']};
      max-width: 90%;
    }}
    .stage {{
      flex: 1;
      width: 100%;
      display: flex;
      justify-content: center;
      align-items: flex-start;
      padding-top: {round(24*scale)}px;
    }}
    </style></head><body>
      <div class="header">
        <div class="eyebrow">{eyebrow}</div>
        <h1>{headline}</h1>
        <p class="sub">{subhead}</p>
        {extra_icons}
      </div>
      <div class="stage">
        {phone_html(img_uri, platform, width=phone_w, height=phone_h, add_status_bar=add_status_bar)}
      </div>
    </body></html>"""


def render_ipad_portrait_slide(
    *,
    theme_key: str,
    eyebrow: str,
    headline: str,
    subhead: str,
    left_uri: str,
    right_uri: str,
    left_bar: bool = False,
    right_bar: bool = False,
    icon_strip_uris: list[str] | None = None,
) -> str:
    """2064 x 2752 iPad 13-inch portrait showcase displaying two crisp live screens side-by-side."""
    t = THEMES[theme_key]
    extra_icons = ""
    if icon_strip_uris:
        imgs = "".join(
            f'<img src="{u}" style="width:176px;height:176px;border-radius:42px;box-shadow:0 20px 40px rgba(0,0,0,0.34);" />'
            for u in icon_strip_uris
        )
        extra_icons = f'<div style="display:flex;justify-content:center;gap:42px;margin-top:64px;">{imgs}</div>'

    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
    {BASE_CSS}
    html, body {{
      width: 2064px;
      height: 2752px;
      background: {t['bg']};
      display: flex;
      flex-direction: column;
      align-items: center;
    }}
    .header {{
      width: 100%;
      padding: 150px 140px 70px;
      text-align: center;
      display: flex;
      flex-direction: column;
      align-items: center;
    }}
    .eyebrow {{
      font-size: 40px;
      font-weight: 700;
      letter-spacing: 0.05em;
      text-transform: uppercase;
      color: {t['eyebrow_fg']};
      background: {t['eyebrow_bg']};
      padding: 16px 38px;
      border-radius: 999px;
      margin-bottom: 40px;
    }}
    h1 {{
      font-size: 132px;
      line-height: 1.05;
      font-weight: 800;
      letter-spacing: -0.03em;
      color: {t['title']};
    }}
    .sub {{
      margin-top: 32px;
      font-size: 52px;
      line-height: 1.35;
      font-weight: 500;
      color: {t['sub']};
      max-width: 1500px;
    }}
    .duo {{
      flex: 1;
      width: 100%;
      display: flex;
      justify-content: center;
      align-items: flex-start;
      gap: 72px;
      padding-top: 48px;
    }}
    </style></head><body>
      <div class="header">
        <div class="eyebrow">{eyebrow}</div>
        <h1>{headline}</h1>
        <p class="sub">{subhead}</p>
        {extra_icons}
      </div>
      <div class="duo">
        {phone_html(left_uri, "ios", width=820, height=1740, add_status_bar=left_bar, style="transform:translateY(36px);")}
        {phone_html(right_uri, "ios", width=820, height=1740, add_status_bar=right_bar, style="transform:translateY(-14px);")}
      </div>
    </body></html>"""


def render_android_tablet_slide(
    *,
    theme_key: str,
    eyebrow: str,
    headline: str,
    subhead: str,
    left_uri: str,
    right_uri: str,
    left_bar: bool = False,
    right_bar: bool = False,
    icon_strip_uris: list[str] | None = None,
) -> str:
    """1920 x 1200 Google Play 10-inch/7-inch landscape tablet showcase."""
    t = THEMES[theme_key]
    extra_icons = ""
    if icon_strip_uris:
        imgs = "".join(
            f'<img src="{u}" style="width:88px;height:88px;border-radius:20px;box-shadow:0 10px 22px rgba(0,0,0,0.34);" />'
            for u in icon_strip_uris
        )
        extra_icons = f'<div style="display:grid;grid-template-columns:repeat(3,88px);gap:18px;margin-top:42px;">{imgs}</div>'

    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
    {BASE_CSS}
    html, body {{
      width: 1920px;
      height: 1200px;
      background: {t['bg']};
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 0 96px;
    }}
    .copy {{
      width: 680px;
      display: flex;
      flex-direction: column;
      align-items: flex-start;
    }}
    .eyebrow {{
      font-size: 24px;
      font-weight: 700;
      letter-spacing: 0.05em;
      text-transform: uppercase;
      color: {t['eyebrow_fg']};
      background: {t['eyebrow_bg']};
      padding: 10px 22px;
      border-radius: 999px;
      margin-bottom: 28px;
    }}
    h1 {{
      font-size: 76px;
      line-height: 1.06;
      font-weight: 800;
      letter-spacing: -0.03em;
      color: {t['title']};
    }}
    .sub {{
      margin-top: 24px;
      font-size: 32px;
      line-height: 1.38;
      font-weight: 500;
      color: {t['sub']};
    }}
    .phones {{
      display: flex;
      align-items: center;
      gap: 44px;
      padding-top: 50px;
    }}
    </style></head><body>
      <div class="copy">
        <div class="eyebrow">{eyebrow}</div>
        <h1>{headline}</h1>
        <p class="sub">{subhead}</p>
        {extra_icons}
      </div>
      <div class="phones">
        {phone_html(left_uri, "android", width=440, height=950, add_status_bar=left_bar, style="transform:translateY(28px);")}
        {phone_html(right_uri, "android", width=440, height=950, add_status_bar=right_bar, style="transform:translateY(-28px);")}
      </div>
    </body></html>"""


def render_play_feature_graphic(icon_uri: str, recipes_uri: str, detail_uri: str) -> str:
    """1024 x 500 Google Play Feature Graphic (opaque, safe margins, bold identity)."""
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
    {BASE_CSS}
    html, body {{
      width: 1024px;
      height: 500px;
      background:
        radial-gradient(circle at 16% 18%, rgba(255, 140, 66, 0.22), transparent 46%),
        radial-gradient(circle at 86% 84%, rgba(236, 90, 31, 0.16), transparent 50%),
        linear-gradient(145deg, #FDF9F3 0%, #F1E4D4 100%);
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 0 54px;
    }}
    .left {{
      width: 470px;
      display: flex;
      flex-direction: column;
      align-items: flex-start;
      z-index: 2;
    }}
    .brand-row {{
      display: flex;
      align-items: center;
      gap: 20px;
      margin-bottom: 22px;
    }}
    .brand-icon {{
      width: 82px;
      height: 82px;
      border-radius: 20px;
      overflow: hidden;
      box-shadow: 0 14px 28px -8px rgba(122, 49, 20, 0.28), inset 0 0 0 1px rgba(0,0,0,0.08);
    }}
    .brand-icon img {{ width: 100%; height: 100%; display: block; }}
    .title {{
      font-size: 56px;
      font-weight: 800;
      letter-spacing: -0.03em;
      color: #231914;
      line-height: 1;
    }}
    .subtitle {{
      font-size: 20px;
      font-weight: 700;
      color: #C44318;
      letter-spacing: 0.02em;
      margin-top: 6px;
    }}
    .tagline {{
      font-size: 26px;
      font-weight: 600;
      line-height: 1.32;
      color: #4D3D35;
      margin-bottom: 24px;
    }}
    .pills {{
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
    }}
    .pill {{
      font-size: 14px;
      font-weight: 700;
      color: #A63612;
      background: rgba(236, 90, 31, 0.12);
      padding: 7px 14px;
      border-radius: 999px;
    }}
    .right {{
      position: relative;
      width: 440px;
      height: 500px;
    }}
    </style></head><body>
      <div class="left">
        <div class="brand-row">
          <div class="brand-icon"><img src="{icon_uri}" alt="Cocotte" /></div>
          <div>
            <div class="title">Cocotte</div>
            <div class="subtitle">Mealie Companion</div>
          </div>
        </div>
        <div class="tagline">Your self-hosted recipes, meal plan, and groceries — natively on Android.</div>
        <div class="pills">
          <span class="pill">Mealie v2</span>
          <span class="pill">Offline Cookbook</span>
          <span class="pill">Meal Planning</span>
        </div>
      </div>
      <div class="right">
        {phone_html(recipes_uri, "android", width=216, height=468, style="position:absolute;left:8px;top:64px;transform:rotate(-5deg);z-index:1;")}
        {phone_html(detail_uri, "android", width=228, height=492, style="position:absolute;right:0px;top:36px;transform:rotate(4deg);z-index:2;")}
      </div>
    </body></html>"""


def main() -> None:
    store_root = ROOT / "docs/store"
    ios_dir = store_root / "app-store"
    gp_dir = store_root / "google-play"

    # Load clean unframed screens
    ios_recipes = b64_git_or_file("docs/screenshots/iphone-recipes.png")
    ios_detail = b64_git_or_file("docs/screenshots/iphone-recipe-detail.png")
    ios_meal = b64_git_or_file("docs/screenshots/iphone-meal-plan.png")
    ios_shopping = b64_png(
        ROOT / "ios/Tests/MealieUISnapshotTests/__Snapshots__/MealieUISnapshotTests/testShoppingListDetailView.1.png"
    )
    ios_settings = b64_png(
        ROOT / "ios/Tests/MealieUISnapshotTests/__Snapshots__/MealieUISnapshotTests/testSettingsViewLocalMode.1.png"
    )
    ios_login = b64_png(
        ROOT / "ios/Tests/MealieUISnapshotTests/__Snapshots__/MealieUISnapshotTests/testLoginViewServerSetup.1.png"
    )

    and_recipes = b64_git_or_file("docs/screenshots/android-recipes.png")
    and_detail = b64_git_or_file("docs/screenshots/android-recipe-detail.png")
    and_meal = b64_git_or_file("docs/screenshots/android-meal-plan.png")
    and_shopping = b64_png(ROOT / "android/app/src/test/roborazzi/ShoppingListDetail_sections.png")
    and_settings = b64_png(ROOT / "android/app/src/test/roborazzi/Settings_localMode.png")
    and_login = b64_png(ROOT / "android/app/src/test/roborazzi/LoginScreen_serverSetup.png")

    icon_master = ROOT / "docs/branding/icon-master.png"
    icon_uris = [
        b64_png(ROOT / f"docs/branding/variants/icon-{cid}.png")
        for cid in ("flame", "sage", "cerise", "cobalt", "porcelain", "obsidian")
    ]

    jobs: list[dict] = []

    with tempfile.TemporaryDirectory() as tmp_str:
        tmp = Path(tmp_str)

        # App icons (1024 for App Store, 512 for Google Play)
        jobs.append(dict(src=str(icon_master), dst=str(ios_dir / "app-icon-1024x1024.png"), width=1024, height=1024))
        jobs.append(dict(src=str(icon_master), dst=str(gp_dir / "app-icon-512x512.png"), width=512, height=512))

        # Google Play Feature Graphic (1024 x 500)
        fg_raw = tmp / "gp_feature.png"
        chrome_render(
            render_play_feature_graphic(icon_uris[0], and_recipes, and_detail),
            fg_raw,
            1024,
            500,
        )
        jobs.append(dict(src=str(fg_raw), dst=str(gp_dir / "feature-graphic-1024x500.png"), width=1024, height=500))

        # 5 Phone Slides focused on core recipe, cooking, planning, shopping, and Mealie/offline workflows
        slides = [
            (
                "01-recipes.png",
                "warm_cream",
                "Cocotte for Mealie",
                "Your recipes,<br/>cleanly organized.",
                "Browse, search, filter, and favorite every dish — synced or offline.",
                ios_recipes,
                and_recipes,
                False,
                False,
                None,
            ),
            (
                "02-recipe-detail.png",
                "flame",
                "Made for the Kitchen",
                "Cook without<br/>the clutter.",
                "Keep-screen-awake mode, clear steps, times, and PDF print.",
                ios_detail,
                and_detail,
                False,
                False,
                None,
            ),
            (
                "03-meal-plan.png",
                "sage",
                "Weekly Meal Plan",
                "Plan your week<br/>at a glance.",
                "Schedule breakfasts, lunches, and dinners straight from your library.",
                ios_meal,
                and_meal,
                False,
                False,
                None,
            ),
            (
                "04-shopping.png",
                "warm_cream",
                "Shopping Lists",
                "Groceries ready,<br/>even offline.",
                "Long-press ingredients to add them or queue offline for later.",
                ios_shopping,
                and_shopping,
                True,
                True,
                None,
            ),
            (
                "05-mealie-or-local.png",
                "obsidian",
                "Flexible by Design",
                "Self-hosted Mealie<br/>or fully offline.",
                "Connect to your server or keep recipes privately on your device.",
                ios_login,
                and_login,
                True,
                True,
                None,
            ),
        ]

        for fname, theme, eyebrow, head, sub, i_uri, a_uri, i_bar, a_bar, strip in slides:
            # App Store 6.9" (1320 x 2868)
            ios_raw = tmp / f"ios_{fname}"
            chrome_render(
                render_portrait_slide(
                    width=1320,
                    height=2868,
                    platform="ios",
                    theme_key=theme,
                    eyebrow=eyebrow,
                    headline=head,
                    subhead=sub,
                    img_uri=i_uri,
                    add_status_bar=i_bar,
                    icon_strip_uris=strip,
                ),
                ios_raw,
                1320,
                2868,
            )
            jobs.append(dict(src=str(ios_raw), dst=str(ios_dir / "iphone-6.9" / fname), width=1320, height=2868))

            # Google Play Phone (1080 x 1920)
            gp_raw = tmp / f"gp_{fname}"
            chrome_render(
                render_portrait_slide(
                    width=1080,
                    height=1920,
                    platform="android",
                    theme_key=theme,
                    eyebrow=eyebrow,
                    headline=head,
                    subhead=sub,
                    img_uri=a_uri,
                    add_status_bar=a_bar,
                    icon_strip_uris=strip,
                ),
                gp_raw,
                1080,
                1920,
            )
            jobs.append(dict(src=str(gp_raw), dst=str(gp_dir / "phone" / fname), width=1080, height=1920))

        # 3 iPad 13" Portrait Slides (2064 x 2752)
        ipad_slides = [
            (
                "01-recipes-and-detail.png",
                "warm_cream",
                "Cocotte for Mealie",
                "Your entire cookbook,<br/>beautifully native.",
                "Browse your collection and cook distraction-free with offline caching and iCloud sync.",
                ios_recipes,
                ios_detail,
                False,
                False,
                None,
            ),
            (
                "02-plan-and-shop.png",
                "sage",
                "Meal Plan & Groceries",
                "Plan the week.<br/>Shop effortlessly.",
                "Schedule meals, manage Mealie shopping lists, and sync items to Apple Reminders.",
                ios_meal,
                ios_shopping,
                False,
                True,
                None,
            ),
            (
                "03-connect-or-offline.png",
                "obsidian",
                "Flexible Setup",
                "Self-hosted Mealie<br/>or fully offline.",
                "Sign in to your Mealie server or store recipes locally with iCloud sync and Reminders.",
                ios_login,
                ios_settings,
                True,
                True,
                None,
            ),
        ]
        for fname, theme, eyebrow, head, sub, l_uri, r_uri, l_bar, r_bar, strip in ipad_slides:
            raw = tmp / f"ipad_{fname}"
            chrome_render(
                render_ipad_portrait_slide(
                    theme_key=theme,
                    eyebrow=eyebrow,
                    headline=head,
                    subhead=sub,
                    left_uri=l_uri,
                    right_uri=r_uri,
                    left_bar=l_bar,
                    right_bar=r_bar,
                    icon_strip_uris=strip,
                ),
                raw,
                2064,
                2752,
            )
            jobs.append(dict(src=str(raw), dst=str(ios_dir / "ipad-13" / fname), width=2064, height=2752))

        # 3 Google Play Tablet Landscape Slides (1920 x 1200)
        tablet_slides = [
            (
                "01-recipes-and-detail.png",
                "warm_cream",
                "Cocotte for Mealie",
                "Your recipes,<br/>beautifully native.",
                "Connect to your self-hosted Mealie server or cook completely offline on Android.",
                and_recipes,
                and_detail,
                False,
                False,
                None,
            ),
            (
                "02-plan-and-shop.png",
                "sage",
                "Meal Plan & Shopping",
                "Plan the week.<br/>Shop effortlessly.",
                "Schedule meals and check off groceries with offline queuing and Material 3 polish.",
                and_meal,
                and_shopping,
                False,
                True,
                None,
            ),
            (
                "03-connect-or-offline.png",
                "obsidian",
                "Flexible Setup",
                "Self-hosted Mealie<br/>or fully offline.",
                "Connect to your own Mealie server anytime, or keep recipes stored locally on your device.",
                and_login,
                and_settings,
                True,
                True,
                None,
            ),
        ]
        for fname, theme, eyebrow, head, sub, l_uri, r_uri, l_bar, r_bar, strip in tablet_slides:
            raw = tmp / f"tab_{fname}"
            chrome_render(
                render_android_tablet_slide(
                    theme_key=theme,
                    eyebrow=eyebrow,
                    headline=head,
                    subhead=sub,
                    left_uri=l_uri,
                    right_uri=r_uri,
                    left_bar=l_bar,
                    right_bar=r_bar,
                    icon_strip_uris=strip,
                ),
                raw,
                1920,
                1200,
            )
            jobs.append(dict(src=str(raw), dst=str(gp_dir / "tablet-10inch" / fname), width=1920, height=1200))

        # Strip alpha & enforce exact dimensions on all store assets in one Swift pass
        jobs_json = tmp / "store_jobs.json"
        jobs_json.write_text(json.dumps(jobs), encoding="utf-8")
        swift_file = tmp / "strip_alpha.swift"
        swift_file.write_text(SWIFT_OPAQUE_TOOL, encoding="utf-8")
        subprocess.run(["/usr/bin/swift", str(swift_file), str(jobs_json)], check=True)

    print(f"Exported {len(jobs)} opaque store assets to docs/store/.")


if __name__ == "__main__":
    main()
