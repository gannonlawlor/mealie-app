#!/usr/bin/env python3
"""Generate and export Cocotte A1 app icons across iOS, Android, and browser extensions.

Renders crisp 1024px masters directly from parameterized vector SVG using headless
Google Chrome, then scales and strips alpha (for iOS App Store compliance) using
macOS CoreGraphics via `/usr/bin/swift`. No third-party Python packages required.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


@dataclass(frozen=True)
class Colorway:
    id: str
    display_name: str
    ios_asset_name: str
    android_prefix: str
    # Light / Default background gradient
    bg_top: str
    bg_bottom: str
    bg_glow: str
    bg_glow_opacity: float
    # Dark mode background gradient (iOS Dark appearance)
    dark_bg_top: str
    dark_bg_bottom: str
    dark_bg_glow: str
    dark_bg_glow_opacity: float
    # Outer enamel disc
    outer_0: str
    outer_1: str
    outer_2: str
    # Stepped inner lid plateau
    inner_0: str
    inner_1: str
    inner_2: str
    # Side handles
    handle_0: str
    handle_1: str
    handle_2: str
    # Rim specular / bevel & hairline
    rim_top: str
    rim_bottom: str
    handle_rim_top: str
    handle_rim_bottom: str
    hairline_light: str
    hairline_dark: str
    # Center knob
    knob_base_0: str
    knob_base_1: str
    knob_base_2: str
    knob_base_3: str
    knob_cap_0: str
    knob_cap_1: str
    knob_cap_2: str
    knob_rim_light: str
    knob_rim_dark: str
    # Shadow tint
    shadow_color: str
    shadow_opacity: float
    ring_shadow_color: str
    knob_shadow_color: str


COLORWAYS: list[Colorway] = [
    Colorway(
        id="flame",
        display_name="Flame",
        ios_asset_name="AppIcon",
        android_prefix="ic_launcher",
        bg_top="#FFFDF9",
        bg_bottom="#F1E6D6",
        bg_glow="#FFFFFF",
        bg_glow_opacity=0.90,
        dark_bg_top="#291C16",
        dark_bg_bottom="#160F0C",
        dark_bg_glow="#5C321E",
        dark_bg_glow_opacity=0.28,
        outer_0="#FF8638",
        outer_1="#EC5A1F",
        outer_2="#BE3311",
        inner_0="#FF974A",
        inner_1="#F26724",
        inner_2="#D14015",
        handle_0="#FA7C32",
        handle_1="#DF4B1A",
        handle_2="#B02F0F",
        rim_top="#FFDDB8",
        rim_bottom="#7A1A05",
        handle_rim_top="#FFD2A3",
        handle_rim_bottom="#7D1D06",
        hairline_light="#FFD6AE",
        hairline_dark="#8C2307",
        knob_base_0="#FFF0C4",
        knob_base_1="#EBC475",
        knob_base_2="#C49343",
        knob_base_3="#9A6D27",
        knob_cap_0="#FFF9E6",
        knob_cap_1="#F0CE84",
        knob_cap_2="#C89847",
        knob_rim_light="#FFF9E6",
        knob_rim_dark="#B38234",
        shadow_color="#7A3114",
        shadow_opacity=0.23,
        ring_shadow_color="#7D2006",
        knob_shadow_color="#6E1B05",
    ),
    Colorway(
        id="sage",
        display_name="Sage",
        ios_asset_name="AppIconSage",
        android_prefix="ic_launcher_sage",
        bg_top="#FAFCF9",
        bg_bottom="#E5EEE3",
        bg_glow="#FFFFFF",
        bg_glow_opacity=0.88,
        dark_bg_top="#18241B",
        dark_bg_bottom="#0D150F",
        dark_bg_glow="#34593C",
        dark_bg_glow_opacity=0.26,
        outer_0="#7CC482",
        outer_1="#499453",
        outer_2="#295E33",
        inner_0="#90D295",
        inner_1="#5AA663",
        inner_2="#357340",
        handle_0="#6EB875",
        handle_1="#3E8449",
        handle_2="#23522C",
        rim_top="#D6F5D8",
        rim_bottom="#13361A",
        handle_rim_top="#C9F0CC",
        handle_rim_bottom="#15381C",
        hairline_light="#CFF2D2",
        hairline_dark="#1C4724",
        knob_base_0="#FFF0C4",
        knob_base_1="#EBC475",
        knob_base_2="#C49343",
        knob_base_3="#9A6D27",
        knob_cap_0="#FFF9E6",
        knob_cap_1="#F0CE84",
        knob_cap_2="#C89847",
        knob_rim_light="#FFF9E6",
        knob_rim_dark="#B38234",
        shadow_color="#1D4525",
        shadow_opacity=0.22,
        ring_shadow_color="#14381B",
        knob_shadow_color="#133319",
    ),
    Colorway(
        id="cerise",
        display_name="Cerise",
        ios_asset_name="AppIconCerise",
        android_prefix="ic_launcher_cerise",
        bg_top="#FFFBFB",
        bg_bottom="#F3E3E6",
        bg_glow="#FFFFFF",
        bg_glow_opacity=0.90,
        dark_bg_top="#29161B",
        dark_bg_bottom="#150B0E",
        dark_bg_glow="#612232",
        dark_bg_glow_opacity=0.28,
        outer_0="#F7596D",
        outer_1="#D42841",
        outer_2="#941228",
        inner_0="#FF7082",
        inner_1="#E33850",
        inner_2="#AB1B32",
        handle_0="#EC4A5F",
        handle_1="#C21F37",
        handle_2="#840F23",
        rim_top="#FFD1D8",
        rim_bottom="#590615",
        handle_rim_top="#FFC4CD",
        handle_rim_bottom="#5E0817",
        hairline_light="#FFCCD4",
        hairline_dark="#6E0B1D",
        knob_base_0="#FFF2CC",
        knob_base_1="#EECA7E",
        knob_base_2="#C79A4B",
        knob_base_3="#9C712B",
        knob_cap_0="#FFFAEB",
        knob_cap_1="#F2D48E",
        knob_cap_2="#CA9E4F",
        knob_rim_light="#FFFAEB",
        knob_rim_dark="#B38638",
        shadow_color="#6E1525",
        shadow_opacity=0.22,
        ring_shadow_color="#660A1B",
        knob_shadow_color="#590817",
    ),
    Colorway(
        id="cobalt",
        display_name="Cobalt",
        ios_asset_name="AppIconCobalt",
        android_prefix="ic_launcher_cobalt",
        bg_top="#FAFDFE",
        bg_bottom="#E3ECF7",
        bg_glow="#FFFFFF",
        bg_glow_opacity=0.90,
        dark_bg_top="#151E2E",
        dark_bg_bottom="#0B111C",
        dark_bg_glow="#284A7E",
        dark_bg_glow_opacity=0.30,
        outer_0="#5B9DFC",
        outer_1="#2E6CE0",
        outer_2="#184196",
        inner_0="#73ADFF",
        inner_1="#3F7EED",
        inner_2="#2152B0",
        handle_0="#4F90F2",
        handle_1="#2660CC",
        handle_2="#143985",
        rim_top="#D1E6FF",
        rim_bottom="#0B2259",
        handle_rim_top="#C4DFFF",
        handle_rim_bottom="#0D255E",
        hairline_light="#CBE2FF",
        hairline_dark="#102C6B",
        knob_base_0="#FFFFFF",
        knob_base_1="#E1E8F2",
        knob_base_2="#AAB6C7",
        knob_base_3="#7B889C",
        knob_cap_0="#FFFFFF",
        knob_cap_1="#EBF0F7",
        knob_cap_2="#B5C0D0",
        knob_rim_light="#FFFFFF",
        knob_rim_dark="#8592A6",
        shadow_color="#16346E",
        shadow_opacity=0.22,
        ring_shadow_color="#0E2861",
        knob_shadow_color="#0C2457",
    ),
    Colorway(
        id="porcelain",
        display_name="Porcelain",
        ios_asset_name="AppIconPorcelain",
        android_prefix="ic_launcher_porcelain",
        bg_top="#FA8A32",
        bg_bottom="#C43D16",
        bg_glow="#FFB05C",
        bg_glow_opacity=0.40,
        dark_bg_top="#542412",
        dark_bg_bottom="#2B1007",
        dark_bg_glow="#913C1B",
        dark_bg_glow_opacity=0.36,
        outer_0="#FFFDF9",
        outer_1="#F5EBDC",
        outer_2="#DBCEB9",
        inner_0="#FFFFFF",
        inner_1="#FAF3E7",
        inner_2="#E5D9C5",
        handle_0="#FCF6EC",
        handle_1="#EBDCCB",
        handle_2="#CFC0AA",
        rim_top="#FFFFFF",
        rim_bottom="#9E8B73",
        handle_rim_top="#FFFFFF",
        handle_rim_bottom="#A39077",
        hairline_light="#FFFFFF",
        hairline_dark="#B3A088",
        knob_base_0="#FFA254",
        knob_base_1="#F06A24",
        knob_base_2="#C93E14",
        knob_base_3="#96280B",
        knob_cap_0="#FFB670",
        knob_cap_1="#F5762C",
        knob_cap_2="#CF4518",
        knob_rim_light="#FFE0BF",
        knob_rim_dark="#9C2A0C",
        shadow_color="#6E1C05",
        shadow_opacity=0.30,
        ring_shadow_color="#9E8B73",
        knob_shadow_color="#8C4826",
    ),
    Colorway(
        id="obsidian",
        display_name="Obsidian",
        ios_asset_name="AppIconObsidian",
        android_prefix="ic_launcher_obsidian",
        bg_top="#292726",
        bg_bottom="#141313",
        bg_glow="#4A4540",
        bg_glow_opacity=0.28,
        dark_bg_top="#1C1B1A",
        dark_bg_bottom="#0B0A0A",
        dark_bg_glow="#36322E",
        dark_bg_glow_opacity=0.24,
        outer_0="#585C66",
        outer_1="#353840",
        outer_2="#1C1E22",
        inner_0="#676C78",
        inner_1="#424650",
        inner_2="#262930",
        handle_0="#4E525C",
        handle_1="#2E3138",
        handle_2="#181A1E",
        rim_top="#B0B7C4",
        rim_bottom="#0A0B0D",
        handle_rim_top="#9AA2B0",
        handle_rim_bottom="#0A0B0D",
        hairline_light="#9AA2B2",
        hairline_dark="#101114",
        knob_base_0="#FFF3C9",
        knob_base_1="#ECC470",
        knob_base_2="#C49340",
        knob_base_3="#946822",
        knob_cap_0="#FFFAEB",
        knob_cap_1="#F2CE7E",
        knob_cap_2="#C99844",
        knob_rim_light="#FFFAEB",
        knob_rim_dark="#A6782B",
        shadow_color="#000000",
        shadow_opacity=0.52,
        ring_shadow_color="#0A0B0D",
        knob_shadow_color="#08090B",
    ),
]


def render_bg_svg(c: Colorway, dark: bool = False) -> str:
    top = c.dark_bg_top if dark else c.bg_top
    bottom = c.dark_bg_bottom if dark else c.bg_bottom
    glow = c.dark_bg_glow if dark else c.bg_glow
    glow_op = c.dark_bg_glow_opacity if dark else c.bg_glow_opacity
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><style>
* {{ margin:0; padding:0; }}
html, body {{ width:1024px; height:1024px; overflow:hidden; background:{top}; }}
svg {{ display:block; width:1024px; height:1024px; }}
</style></head><body>
<svg viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{top}"/>
      <stop offset="100%" stop-color="{bottom}"/>
    </linearGradient>
    <radialGradient id="bgGlow" cx="50%" cy="46%" r="54%">
      <stop offset="0%" stop-color="{glow}" stop-opacity="{glow_op}"/>
      <stop offset="100%" stop-color="{bottom}" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  <rect width="1024" height="1024" fill="url(#bgGlow)"/>
</svg>
</body></html>"""


def render_cocotte_svg(
    c: Colorway,
    *,
    include_bg: bool = True,
    dark: bool = False,
    scale: float = 0.93,
    squircle_clip: bool = False,
) -> str:
    top = c.dark_bg_top if dark else c.bg_top
    bottom = c.dark_bg_bottom if dark else c.bg_bottom
    glow = c.dark_bg_glow if dark else c.bg_glow
    glow_op = c.dark_bg_glow_opacity if dark else c.bg_glow_opacity
    shadow_color = "#000000" if dark else c.shadow_color
    shadow_opacity = min(0.55, c.shadow_opacity + 0.22) if dark else c.shadow_opacity

    body_bg = "transparent" if (not include_bg or squircle_clip) else top
    clip_def = (
        '<clipPath id="squircle"><rect x="0" y="0" width="1024" height="1024" rx="228" ry="228"/></clipPath>'
        if squircle_clip
        else ""
    )
    clip_open = '<g clip-path="url(#squircle)">' if squircle_clip else ""
    clip_close = "</g>" if squircle_clip else ""
    bg_rects = (
        f'<rect width="1024" height="1024" fill="url(#bg)"/>'
        f'<rect width="1024" height="1024" fill="url(#bgGlow)"/>'
        if include_bg
        else ""
    )

    return f"""<!doctype html>
<html><head><meta charset="utf-8"><style>
* {{ margin:0; padding:0; box-sizing:border-box; }}
html, body {{ width:1024px; height:1024px; overflow:hidden; background:{body_bg}; }}
svg {{ display:block; width:1024px; height:1024px; }}
</style></head><body>
<svg viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
  <defs>
    {clip_def}
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{top}"/>
      <stop offset="100%" stop-color="{bottom}"/>
    </linearGradient>
    <radialGradient id="bgGlow" cx="50%" cy="46%" r="54%">
      <stop offset="0%" stop-color="{glow}" stop-opacity="{glow_op}"/>
      <stop offset="100%" stop-color="{bottom}" stop-opacity="0"/>
    </radialGradient>

    <linearGradient id="enamelOuter" x1="0.2" y1="0.05" x2="0.8" y2="0.95">
      <stop offset="0%" stop-color="{c.outer_0}"/>
      <stop offset="48%" stop-color="{c.outer_1}"/>
      <stop offset="100%" stop-color="{c.outer_2}"/>
    </linearGradient>
    <linearGradient id="enamelInner" x1="0.25" y1="0.05" x2="0.75" y2="0.95">
      <stop offset="0%" stop-color="{c.inner_0}"/>
      <stop offset="55%" stop-color="{c.inner_1}"/>
      <stop offset="100%" stop-color="{c.inner_2}"/>
    </linearGradient>
    <linearGradient id="rimHighlight" x1="0.5" y1="0" x2="0.5" y2="1">
      <stop offset="0%" stop-color="{c.rim_top}" stop-opacity="0.76"/>
      <stop offset="45%" stop-color="#FFFFFF" stop-opacity="0.06"/>
      <stop offset="100%" stop-color="{c.rim_bottom}" stop-opacity="0.38"/>
    </linearGradient>
    <linearGradient id="handleGrad" x1="0.5" y1="0" x2="0.5" y2="1">
      <stop offset="0%" stop-color="{c.handle_0}"/>
      <stop offset="52%" stop-color="{c.handle_1}"/>
      <stop offset="100%" stop-color="{c.handle_2}"/>
    </linearGradient>
    <linearGradient id="handleRim" x1="0.5" y1="0" x2="0.5" y2="1">
      <stop offset="0%" stop-color="{c.handle_rim_top}" stop-opacity="0.65"/>
      <stop offset="42%" stop-color="#FFFFFF" stop-opacity="0.0"/>
      <stop offset="100%" stop-color="{c.handle_rim_bottom}" stop-opacity="0.25"/>
    </linearGradient>

    <linearGradient id="knobBase" x1="0.25" y1="0.1" x2="0.75" y2="0.92">
      <stop offset="0%" stop-color="{c.knob_base_0}"/>
      <stop offset="38%" stop-color="{c.knob_base_1}"/>
      <stop offset="82%" stop-color="{c.knob_base_2}"/>
      <stop offset="100%" stop-color="{c.knob_base_3}"/>
    </linearGradient>
    <radialGradient id="knobCap" cx="38%" cy="32%" r="68%">
      <stop offset="0%" stop-color="{c.knob_cap_0}"/>
      <stop offset="45%" stop-color="{c.knob_cap_1}"/>
      <stop offset="100%" stop-color="{c.knob_cap_2}"/>
    </radialGradient>

    <filter id="potShadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="26" stdDeviation="28" flood-color="{shadow_color}" flood-opacity="{shadow_opacity}"/>
      <feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="{shadow_color}" flood-opacity="{shadow_opacity * 0.65:.3f}"/>
    </filter>
    <filter id="ringShadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="8" stdDeviation="11" flood-color="{c.ring_shadow_color}" flood-opacity="0.30"/>
    </filter>
    <filter id="knobShadow" x="-40%" y="-40%" width="180%" height="180%">
      <feDropShadow dx="0" dy="14" stdDeviation="14" flood-color="{c.knob_shadow_color}" flood-opacity="0.38"/>
      <feDropShadow dx="0" dy="4" stdDeviation="4" flood-color="{c.knob_shadow_color}" flood-opacity="0.24"/>
    </filter>
    <filter id="softGlow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur stdDeviation="16"/>
    </filter>
  </defs>

  {clip_open}
  {bg_rects}
  <g transform="translate(512 512) scale({scale}) translate(-512 -512)">
    <g filter="url(#potShadow)">
      <path d="M 278 424 L 194 424 C 150 424 134 456 134 512 C 134 568 150 600 194 600 L 278 600 Z"
            fill="none" stroke="url(#handleGrad)" stroke-width="34" stroke-linejoin="round" stroke-linecap="round"/>
      <path d="M 278 424 L 194 424 C 150 424 134 456 134 512 C 134 568 150 600 194 600 L 278 600 Z"
            fill="none" stroke="url(#handleRim)" stroke-width="26" stroke-linejoin="round" stroke-linecap="round"/>

      <path d="M 746 424 L 830 424 C 874 424 890 456 890 512 C 890 568 874 600 830 600 L 746 600 Z"
            fill="none" stroke="url(#handleGrad)" stroke-width="34" stroke-linejoin="round" stroke-linecap="round"/>
      <path d="M 746 424 L 830 424 C 874 424 890 456 890 512 C 890 568 874 600 830 600 L 746 600 Z"
            fill="none" stroke="url(#handleRim)" stroke-width="26" stroke-linejoin="round" stroke-linecap="round"/>

      <circle cx="512" cy="512" r="286" fill="url(#enamelOuter)"/>
      <circle cx="512" cy="512" r="282" fill="none" stroke="url(#rimHighlight)" stroke-width="8"/>
      <ellipse cx="458" cy="368" rx="140" ry="64" transform="rotate(-18 458 368)"
               fill="#FFFFFF" fill-opacity="0.16" filter="url(#softGlow)"/>
    </g>

    <g filter="url(#ringShadow)">
      <circle cx="512" cy="512" r="204" fill="url(#enamelInner)"/>
      <circle cx="512" cy="512" r="201.5" fill="none" stroke="url(#rimHighlight)" stroke-width="5"/>
    </g>

    <circle cx="512" cy="512" r="126" fill="none" stroke="{c.hairline_light}" stroke-opacity="0.30" stroke-width="3.5"/>
    <circle cx="512" cy="512" r="129.5" fill="none" stroke="{c.hairline_dark}" stroke-opacity="0.22" stroke-width="3"/>

    <g filter="url(#knobShadow)">
      <circle cx="512" cy="512" r="68" fill="url(#knobBase)"/>
      <circle cx="512" cy="512" r="57" fill="url(#knobCap)"/>
      <circle cx="512" cy="512" r="65.5" fill="none" stroke="{c.knob_rim_light}" stroke-opacity="0.68" stroke-width="3"/>
      <circle cx="512" cy="512" r="55" fill="none" stroke="{c.knob_rim_dark}" stroke-opacity="0.20" stroke-width="2.5"/>
    </g>
  </g>
  {clip_close}
</svg>
</body></html>"""


def render_tinted_svg() -> str:
    """Grayscale cocotte on dark neutral canvas for iOS Tinted appearance."""
    return """<!doctype html>
<html><head><meta charset="utf-8"><style>
* { margin:0; padding:0; box-sizing:border-box; }
html, body { width:1024px; height:1024px; overflow:hidden; background:#1E1E1E; }
svg { display:block; width:1024px; height:1024px; }
</style></head><body>
<svg viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="tBg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#292929"/>
      <stop offset="100%" stop-color="#141414"/>
    </linearGradient>
    <linearGradient id="tOuter" x1="0.2" y1="0.05" x2="0.8" y2="0.95">
      <stop offset="0%" stop-color="#EFEFEF"/>
      <stop offset="55%" stop-color="#CCCCCC"/>
      <stop offset="100%" stop-color="#9E9E9E"/>
    </linearGradient>
    <linearGradient id="tInner" x1="0.25" y1="0.05" x2="0.75" y2="0.95">
      <stop offset="0%" stop-color="#F7F7F7"/>
      <stop offset="60%" stop-color="#DADADA"/>
      <stop offset="100%" stop-color="#B5B5B5"/>
    </linearGradient>
    <radialGradient id="tKnob" cx="38%" cy="32%" r="68%">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="55%" stop-color="#E6E6E6"/>
      <stop offset="100%" stop-color="#BFBFBF"/>
    </radialGradient>
    <filter id="tShadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000000" flood-opacity="0.45"/>
    </filter>
  </defs>
  <rect width="1024" height="1024" fill="url(#tBg)"/>
  <g transform="translate(512 512) scale(0.93) translate(-512 -512)">
    <g filter="url(#tShadow)">
      <path d="M 278 424 L 194 424 C 150 424 134 456 134 512 C 134 568 150 600 194 600 L 278 600 Z"
            fill="none" stroke="url(#tOuter)" stroke-width="34" stroke-linejoin="round" stroke-linecap="round"/>
      <path d="M 746 424 L 830 424 C 874 424 890 456 890 512 C 890 568 874 600 830 600 L 746 600 Z"
            fill="none" stroke="url(#tOuter)" stroke-width="34" stroke-linejoin="round" stroke-linecap="round"/>
      <circle cx="512" cy="512" r="286" fill="url(#tOuter)"/>
    </g>
    <circle cx="512" cy="512" r="204" fill="url(#tInner)" stroke="#555555" stroke-opacity="0.35" stroke-width="4"/>
    <circle cx="512" cy="512" r="127" fill="none" stroke="#444444" stroke-opacity="0.28" stroke-width="4"/>
    <g filter="url(#tShadow)">
      <circle cx="512" cy="512" r="68" fill="url(#tKnob)"/>
    </g>
  </g>
</svg>
</body></html>"""


def render_monochrome_svg(scale: float = 0.66) -> str:
    """Crisp white silhouette for Android Material You themed icons."""
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><style>
* {{ margin:0; padding:0; box-sizing:border-box; }}
html, body {{ width:1024px; height:1024px; overflow:hidden; background:transparent; }}
svg {{ display:block; width:1024px; height:1024px; }}
</style></head><body>
<svg viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <mask id="cutouts">
      <rect width="1024" height="1024" fill="white"/>
      <!-- Clean stepped groove & knob ring cutouts so the cocotte reads unmistakably in 1-bit monochrome -->
      <circle cx="512" cy="512" r="204" fill="none" stroke="black" stroke-width="18"/>
      <circle cx="512" cy="512" r="88" fill="none" stroke="black" stroke-width="22"/>
    </mask>
  </defs>
  <g transform="translate(512 512) scale({scale}) translate(-512 -512)" mask="url(#cutouts)">
    <path d="M 278 424 L 194 424 C 150 424 134 456 134 512 C 134 568 150 600 194 600 L 278 600 Z"
          fill="none" stroke="#FFFFFF" stroke-width="38" stroke-linejoin="round" stroke-linecap="round"/>
    <path d="M 746 424 L 830 424 C 874 424 890 456 890 512 C 890 568 874 600 830 600 L 746 600 Z"
          fill="none" stroke="#FFFFFF" stroke-width="38" stroke-linejoin="round" stroke-linecap="round"/>
    <circle cx="512" cy="512" r="286" fill="#FFFFFF"/>
  </g>
</svg>
</body></html>"""


SWIFT_IMAGE_TOOL = r"""
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Job: Decodable {
    let src: String
    let dst: String
    let size: Int
    let opaque: Bool
}

let args = CommandLine.arguments
guard args.count == 2 else {
    fputs("Usage: tool jobs.json\n", stderr)
    exit(1)
}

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

    let bitmapInfo: UInt32 = job.opaque
        ? CGImageAlphaInfo.noneSkipLast.rawValue
        : CGImageAlphaInfo.premultipliedLast.rawValue

    guard let ctx = CGContext(
        data: nil,
        width: job.size,
        height: job.size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fputs("Failed to create context for \(job.dst)\n", stderr)
        exit(1)
    }
    ctx.interpolationQuality = .high
    if !job.opaque {
        ctx.clear(CGRect(x: 0, y: 0, width: job.size, height: job.size))
    }
    ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: job.size, height: job.size))

    guard let outImg = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(dstURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to encode \(job.dst)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, outImg, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Failed to write \(job.dst)\n", stderr)
        exit(1)
    }
}
"""


def chrome_render(html_content: str, out_png: Path, transparent: bool = False) -> None:
    html_path = out_png.with_suffix(".html")
    html_path.write_text(html_content, encoding="utf-8")
    cmd = [
        CHROME,
        "--headless=new",
        "--disable-gpu",
        "--hide-scrollbars",
        "--force-device-scale-factor=1",
        "--window-size=1024,1024",
    ]
    if transparent:
        cmd.append("--default-background-color=00000000")
    cmd.extend([f"--screenshot={out_png}", html_path.as_uri()])
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> None:
    if not Path(CHROME).exists():
        raise SystemExit(f"Google Chrome not found at {CHROME}")

    ios_xcassets = ROOT / "ios/Darwin/Assets.xcassets"
    ios_ui_xcassets = ROOT / "ios/Sources/MealieUI/Resources/Module.xcassets"
    android_res = ROOT / "android/app/src/main/res"
    branding_dir = ROOT / "docs/branding"
    variants_dir = branding_dir / "variants"
    variants_dir.mkdir(parents=True, exist_ok=True)

    jobs: list[dict] = []

    with tempfile.TemporaryDirectory() as tmp_str:
        tmp = Path(tmp_str)

        # Shared tinted (iOS) & monochrome (Android) masters
        tinted_raw = tmp / "tinted.png"
        chrome_render(render_tinted_svg(), tinted_raw, transparent=False)

        mono_raw = tmp / "monochrome.png"
        chrome_render(render_monochrome_svg(scale=0.66), mono_raw, transparent=True)

        # Rounded extension icons for all 6 colorways (Flame at icons/, alternates at icons/<id>/)
        safari_ext_icons_root = (
            ROOT / "extension/safari/Mealie Saver/Mealie Saver Extension/Resources/icons"
        )
        for c in COLORWAYS:
            ext_rounded_raw = tmp / f"extension_rounded_{c.id}.png"
            chrome_render(
                render_cocotte_svg(c, include_bg=True, dark=False, scale=0.93, squircle_clip=True),
                ext_rounded_raw,
                transparent=True,
            )
            if c.id == "flame":
                jobs.append(
                    dict(
                        src=str(ext_rounded_raw),
                        dst=str(branding_dir / "extension-icon-rounded.png"),
                        size=1024,
                        opaque=False,
                    )
                )
            for ext_size in (16, 32, 48, 128):
                rel = f"icon-{ext_size}.png" if c.id == "flame" else f"{c.id}/icon-{ext_size}.png"
                jobs.append(
                    dict(
                        src=str(ext_rounded_raw),
                        dst=str(ROOT / "extension/icons" / rel),
                        size=ext_size,
                        opaque=False,
                    )
                )
                if safari_ext_icons_root.exists():
                    jobs.append(
                        dict(
                            src=str(ext_rounded_raw),
                            dst=str(safari_ext_icons_root / rel),
                            size=ext_size,
                            opaque=False,
                        )
                    )

            # Safari container macOS app icons use the default Flame colorway
            if c.id == "flame":
                safari_app_icon_dir = (
                    ROOT / "extension/safari/Mealie Saver/Mealie Saver/Assets.xcassets/AppIcon.appiconset"
                )
                if safari_app_icon_dir.exists():
                    for fname, px in [
                        ("mac-icon-16@1x.png", 16),
                        ("mac-icon-16@2x.png", 32),
                        ("mac-icon-32@1x.png", 32),
                        ("mac-icon-32@2x.png", 64),
                        ("mac-icon-128@1x.png", 128),
                        ("mac-icon-128@2x.png", 256),
                        ("mac-icon-256@1x.png", 256),
                        ("mac-icon-256@2x.png", 512),
                        ("mac-icon-512@1x.png", 512),
                        ("mac-icon-512@2x.png", 1024),
                    ]:
                        jobs.append(
                            dict(src=str(ext_rounded_raw), dst=str(safari_app_icon_dir / fname), size=px, opaque=False)
                        )
                    safari_res_icon = ROOT / "extension/safari/Mealie Saver/Mealie Saver/Resources/Icon.png"
                    if safari_res_icon.parent.exists():
                        jobs.append(
                            dict(src=str(ext_rounded_raw), dst=str(safari_res_icon), size=512, opaque=False)
                        )

        # Render every colorway
        for c in COLORWAYS:
            light_raw = tmp / f"{c.id}_light.png"
            dark_raw = tmp / f"{c.id}_dark.png"
            bg_raw = tmp / f"{c.id}_bg.png"
            fg_raw = tmp / f"{c.id}_fg.png"

            chrome_render(render_cocotte_svg(c, include_bg=True, dark=False, scale=0.93), light_raw, transparent=False)
            chrome_render(render_cocotte_svg(c, include_bg=True, dark=True, scale=0.93), dark_raw, transparent=False)
            chrome_render(render_bg_svg(c, dark=False), bg_raw, transparent=False)
            # Android adaptive foreground sits inside the inner 66% safe zone (108dp canvas -> ~72dp icon)
            chrome_render(render_cocotte_svg(c, include_bg=False, dark=False, scale=0.66), fg_raw, transparent=True)

            # Save master / variant PNGs in docs/branding
            if c.id == "flame":
                jobs.append(dict(src=str(light_raw), dst=str(branding_dir / "icon-master.png"), size=1024, opaque=True))
            jobs.append(dict(src=str(light_raw), dst=str(variants_dir / f"icon-{c.id}.png"), size=1024, opaque=True))
            jobs.append(dict(src=str(dark_raw), dst=str(variants_dir / f"icon-{c.id}-dark.png"), size=1024, opaque=True))

            # 1) iOS .appiconset (opaque 1024px default, dark, tinted)
            appiconset = ios_xcassets / f"{c.ios_asset_name}.appiconset"
            appiconset.mkdir(parents=True, exist_ok=True)
            ios_entries = []
            for fname, appearance, src_path in [
                (f"{c.ios_asset_name}.png", None, light_raw),
                (f"{c.ios_asset_name}-dark.png", "dark", dark_raw),
                (f"{c.ios_asset_name}-tinted.png", "tinted", tinted_raw),
            ]:
                jobs.append(dict(src=str(src_path), dst=str(appiconset / fname), size=1024, opaque=True))
                entry: dict = dict(filename=fname, idiom="universal", platform="ios", size="1024x1024")
                if appearance:
                    entry["appearances"] = [dict(appearance="luminosity", value=appearance)]
                ios_entries.append(entry)
            (appiconset / "Contents.json").write_text(
                json.dumps(dict(images=ios_entries, info=dict(author="xcode", version=1)), indent=2) + "\n",
                encoding="utf-8",
            )

            # 2) iOS in-app preview thumbnail in MealieUI Module.xcassets
            preview_set = ios_ui_xcassets / f"AppIconPreview-{c.id}.imageset"
            preview_set.mkdir(parents=True, exist_ok=True)
            preview_fname = f"AppIconPreview-{c.id}.png"
            jobs.append(dict(src=str(light_raw), dst=str(preview_set / preview_fname), size=256, opaque=True))
            (preview_set / "Contents.json").write_text(
                json.dumps(
                    dict(
                        images=[dict(filename=preview_fname, idiom="universal")],
                        info=dict(author="xcode", version=1),
                    ),
                    indent=2,
                )
                + "\n",
                encoding="utf-8",
            )

            # 3) Android in-app preview thumbnail in drawable-nodpi
            jobs.append(
                dict(
                    src=str(light_raw),
                    dst=str(android_res / f"drawable-nodpi/icon_preview_{c.id}.png"),
                    size=256,
                    opaque=True,
                )
            )

            # 4) Android adaptive icon XML + launcher layers across all 5 densities
            anydpi_xml = android_res / f"mipmap-anydpi/{c.android_prefix}.xml"
            anydpi_xml.parent.mkdir(parents=True, exist_ok=True)
            anydpi_xml.write_text(
                '<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                f'    <background android:drawable="@mipmap/{c.android_prefix}_background" />\n'
                f'    <foreground android:drawable="@mipmap/{c.android_prefix}_foreground" />\n'
                f'    <monochrome android:drawable="@mipmap/{c.android_prefix}_monochrome" />\n'
                "</adaptive-icon>\n",
                encoding="utf-8",
            )

            for density, scale in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
                folder = android_res / f"mipmap-{density}"
                adaptive_px = round(108 * scale)
                legacy_px = round(48 * scale)
                jobs.append(
                    dict(src=str(bg_raw), dst=str(folder / f"{c.android_prefix}_background.png"), size=adaptive_px, opaque=True)
                )
                jobs.append(
                    dict(src=str(fg_raw), dst=str(folder / f"{c.android_prefix}_foreground.png"), size=adaptive_px, opaque=False)
                )
                jobs.append(
                    dict(src=str(mono_raw), dst=str(folder / f"{c.android_prefix}_monochrome.png"), size=adaptive_px, opaque=False)
                )
                jobs.append(
                    dict(src=str(light_raw), dst=str(folder / f"{c.android_prefix}.png"), size=legacy_px, opaque=True)
                )

        # Batch-process all resize & alpha-stripping jobs in a single Swift invocation
        jobs_json = tmp / "jobs.json"
        jobs_json.write_text(json.dumps(jobs), encoding="utf-8")
        swift_file = tmp / "process.swift"
        swift_file.write_text(SWIFT_IMAGE_TOOL, encoding="utf-8")
        subprocess.run(["/usr/bin/swift", str(swift_file), str(jobs_json)], check=True)

    print(
        f"Exported {len(COLORWAYS)} Cocotte A1 colorways "
        f"({len(jobs)} PNG assets across iOS, Android, previews, and extensions)."
    )


if __name__ == "__main__":
    main()
