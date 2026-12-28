#!/usr/bin/env python3
"""Copy the public Talewright docs from a squid-farm/talewright checkout into this site.

The docs are maintained in squid-farm/talewright under docs/. This script only
copies them for publishing; never edit the generated docs/ folder here. Jekyll
renders the Markdown, and _plugins/talewright_docs.rb derives page titles,
descriptions, sidebar order and link targets from that rendered output.
"""

import argparse
from pathlib import Path, PurePosixPath
import shutil
import sys

# Developer/technical material stays on GitHub, outside the public flow.
EXCLUDED = ("developer/", "guide/debugger-test-plan.md")


def is_public(rel):
    return rel.endswith(".md") and not any(rel == e or rel.startswith(e) for e in EXCLUDED)


def output_name(rel):
    """docs/guide/README.md becomes docs/guide/index.md so it serves at /docs/guide/."""
    path = PurePosixPath(rel)
    return str(path.with_name("index.md")) if path.name == "README.md" else rel


def yaml_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("talewright", type=Path, help="Path to a squid-farm/talewright checkout")
    parser.add_argument("output", type=Path, help="Output folder, normally docs")
    parser.add_argument("--commit", default="", help="Source commit recorded on each page")
    args = parser.parse_args()

    source = args.talewright / "docs"
    if not (source / "README.md").is_file():
        sys.exit(f"No docs/README.md found under {args.talewright}")
    files = sorted(p.relative_to(source).as_posix() for p in source.rglob("*") if p.is_file())
    public = [f for f in files if is_public(f)]
    assets = [f for f in files if f.startswith("images/")]

    if args.output.exists():
        shutil.rmtree(args.output)
    for rel in public:
        text = (source / rel).read_text(encoding="utf-8")
        if text.startswith("---"):
            sys.exit(f"{rel}: front matter in source docs is not supported.")
        front = [
            "---",
            "layout: doc",
            f"section: {rel.split('/')[0] if '/' in rel else 'home'}",
            f"source_path: {yaml_string('docs/' + rel)}",
            f"source_commit: {yaml_string(args.commit)}",
            # Talemark examples use braces; never let Liquid interpret doc content.
            "render_with_liquid: false",
            "---",
        ]
        target = args.output / output_name(rel)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("\n".join(front) + "\n" + text, encoding="utf-8")
    for rel in assets:
        target = args.output / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source / rel, target)
    print(f"Published {len(public)} docs pages and {len(assets)} images to {args.output}")


if __name__ == "__main__":
    main()
