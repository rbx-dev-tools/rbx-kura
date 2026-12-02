"""MkDocs hook: the current version in the pages, so a release edits no page.

`{{ kura.version }}` is replaced by the version of `src/pesde.toml`, the source
of truth, and `{{ kura.tag }}` by its git tag, `v` followed by it. Another
`{{ kura.` placeholder fails the build. Read on GitHub, a page shows the
placeholder as it is written.
"""

import re
from pathlib import Path

from mkdocs.exceptions import PluginError

PLACEHOLDER = re.compile(r"\{\{\s*kura\.(\w+)\s*\}\}")


def on_page_markdown(markdown, page, config, files, **kwargs):
    manifest = Path(config["docs_dir"]).resolve().parent / "src" / "pesde.toml"
    found = re.search(r'^version = "([^"]+)"', manifest.read_text(encoding="utf-8"), re.MULTILINE)
    if found is None:
        raise PluginError(f"no version in {manifest}")
    values = {"version": found.group(1), "tag": "v" + found.group(1)}

    def replace(match):
        name = match.group(1)
        if name not in values:
            raise PluginError(f"{page.file.src_path}: unknown placeholder {match.group(0)}")
        return values[name]

    return PLACEHOLDER.sub(replace, markdown)
