"""Prototype B only: serves docs/ in place, with the new home page of lookproto/home-b.md
in place of docs/index.md, full width (no navigation, no table of contents)."""

from pathlib import Path

HOME = Path(__file__).resolve().parent.parent / "home-b.md"


def on_page_markdown(markdown, page, **kwargs):
    if page.file.src_uri != "index.md":
        return markdown
    page.meta["hide"] = ["navigation", "toc"]
    page.meta["title"] = "Home"
    return HOME.read_text(encoding="utf-8")
