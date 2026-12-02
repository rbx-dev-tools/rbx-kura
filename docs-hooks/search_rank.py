"""MkDocs hook: what the search of the site finds first.

The internal pages (the requirements, the design, the bench) use every word a
game developer searches for, "migration" included, and are many times longer
than the guides: left alone, they come first. They stay on the site, linked
from the Internals page, but the search leaves them out, and the guides a game
developer reads first rank above the other pages.
"""

# Pages the search leaves out, by their path under docs/.
EXCLUDED = ("design.md", "requirements.md", "bench.md", "bench-baseline.md")

# Pages ranked above the others (Material's `search.boost`, 1 by default).
BOOSTED = {
    "getting-started.md": 2,
    "cheat-sheet.md": 2,
    "guides/roblox-serializers.md": 2,
    "guides/migrations.md": 2,
    "guides/reading-data.md": 2,
    "guides/studio-and-testing.md": 2,
}


def on_page_markdown(markdown, page, config, files, **kwargs):
    path = page.file.src_uri
    search = dict(page.meta.get("search") or {})
    if path in EXCLUDED:
        search["exclude"] = True
    elif path in BOOSTED:
        search["boost"] = BOOSTED[path]
    if search:
        page.meta["search"] = search
    return markdown
