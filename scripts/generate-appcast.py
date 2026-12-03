#!/usr/bin/env python3
"""生成符合 Sparkle 2.x 规范的 appcast.xml（严格使用外部传入的真实 DMG 字节数与 EdDSA 签名）。"""

import argparse
import email.utils
import os
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timezone


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Sparkle 2.x appcast.xml")
    parser.add_argument("--version", required=True, help="Marketing version (e.g. 1.0.0)")
    parser.add_argument("--build", required=True, help="CFBundleVersion build number (e.g. 100)")
    parser.add_argument("--dmg-path", required=True, help="Path to signed DMG file")
    parser.add_argument("--download-url", required=True, help="Public HTTPS download URL of DMG")
    parser.add_argument("--ed-signature", required=True, help="Sparkle Ed25519 signature string")
    parser.add_argument("--min-macos", default="14.0", help="Minimum macOS version")
    parser.add_argument("--title", default="Torus", help="Feed title")
    parser.add_argument("--output", required=True, help="Output appcast.xml path")
    args = parser.parse_args()

    if not os.path.isfile(args.dmg_path):
        print(f"ERROR: DMG file not found: {args.dmg_path}", file=sys.stderr)
        return 1
    if not args.ed_signature.strip():
        print("ERROR: --ed-signature must be non-empty", file=sys.stderr)
        return 1

    dmg_size = os.path.getsize(args.dmg_path)
    pub_date = email.utils.format_datetime(datetime.now(timezone.utc))

    sparkle_ns = "http://www.andymatuschak.org/xml-namespaces/sparkle"
    ET.register_namespace("sparkle", sparkle_ns)

    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = f"{args.title} Updates"
    ET.SubElement(channel, "description").text = "Torus macOS Menu Bar Status & Control Center"
    ET.SubElement(channel, "language").text = "en"

    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"Torus {args.version}"
    ET.SubElement(item, "pubDate").text = pub_date
    ET.SubElement(item, f"{{{sparkle_ns}}}version").text = args.build
    ET.SubElement(item, f"{{{sparkle_ns}}}shortVersionString").text = args.version
    ET.SubElement(item, f"{{{sparkle_ns}}}minimumSystemVersion").text = args.min_macos
    ET.SubElement(
        item,
        "enclosure",
        {
            "url": args.download_url,
            "length": str(dmg_size),
            "type": "application/octet-stream",
            f"{{{sparkle_ns}}}edSignature": args.ed_signature.strip(),
        },
    )

    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    tree = ET.ElementTree(rss)
    ET.indent(tree, space="  ")
    tree.write(args.output, encoding="utf-8", xml_declaration=True)
    print(f"Generated appcast: {args.output} ({dmg_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
