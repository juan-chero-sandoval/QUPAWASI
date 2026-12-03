"""Extract the deployed web's static SVG primitives, without executing JS.

Usage: python scripts/importar_iconos_web.py BUNDLE_JS PWA_ICON_SVG
The source must be the public module referenced by the deployed index.html.
"""
from pathlib import Path
import hashlib
import re
import shutil
import sys
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
bundle, brand = map(Path, sys.argv[1:3])
source = bundle.read_text(encoding="utf-8")
aliases = dict(home="u2", leaf="K0", pin="It", gift="mr", user="gE", qr="Ax",
              bolt="x2", check="Cs", lock="G0", back="la", flame="EE", info="d2",
              close="vE", recycle="Zr", edit="va", trash="Ns", eye="Td", eye_off="Nd",
              add="J0", shield="h2", warning="wt", block="_E", success="Bs", robot="ts",
              camera="f2", globe="yE", trophy="CE", sprout="BE", tree="p2", inbox="_i",
              bottle="Q0", can="wE", star="Y0", coffee="m2", phone="g2", card="E2",
              printer="Ld", cup="v2", target="_2", bus="y2", percent="C2", book="B2",
              tag="AE", sun="FE", ticket="w2", bell="DE", award="Bo")
output = root / "apps/mobile/assets/icons/web"
output.mkdir(parents=True, exist_ok=True)
for name, alias in aliases.items():
    match = re.search(r"function " + re.escape(alias) + r"\(e\)\{(.*?)\}(?=function |const )", source)
    if not match:
        raise ValueError(f"Missing verified SVG function: {alias}")
    svg = ET.Element("svg", xmlns="http://www.w3.org/2000/svg", viewBox="0 0 24 24",
                     fill="none", stroke="currentColor", **{"stroke-width": "1.7",
                     "stroke-linecap": "round", "stroke-linejoin": "round"})
    for primitive in re.finditer(r'c\.jsx\("(path|circle|rect)",\{([^{}]+)\}\)', match[1]):
        attrs = {key: value for key, value in re.findall(r'(\w+):"([^"]*)"', primitive[2])}
        if not attrs or set(attrs) - {"d", "cx", "cy", "r", "x", "y", "width", "height", "rx", "fill", "stroke"}:
            raise ValueError(f"Unsupported primitive: {name}")
        ET.SubElement(svg, primitive[1], attrs)
    if not len(svg):
        raise ValueError(f"Empty icon: {name}")
    ET.ElementTree(svg).write(output / f"{name}.svg", encoding="unicode")
brand_root = ET.fromstring(brand.read_text(encoding="utf-8-sig"))
if brand_root.get("viewBox") != "0 0 512 512":
    raise ValueError("Unexpected web brand geometry")
brand_output = root / "apps/mobile/assets/branding"
brand_output.mkdir(parents=True, exist_ok=True)
shutil.copyfile(brand, brand_output / "web-icon.svg")
print(f"Imported {len(aliases)} SVG icons and original web brand.")
print("Bundle SHA256:", hashlib.sha256(bundle.read_bytes()).hexdigest())
print("Brand SHA256:", hashlib.sha256(brand.read_bytes()).hexdigest())
