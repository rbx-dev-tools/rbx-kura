"""MkDocs hook: links from a page to a file of the repository outside docs/.

The pages of docs/ are read on GitHub as much as on the site, so they link to
the rest of the repository with relative paths (`../spec/README.md`). The site
does not carry those files: each such link becomes a link to the file on
GitHub, on the main branch. A link to a file that does not exist fails the
build, as a broken link between pages does (`strict: true` in mkdocs.yml).
"""

import re
from pathlib import Path

from mkdocs.exceptions import PluginError

# An inline link: `](target)`, the target with no space or closing parenthesis.
LINK = re.compile(r"(\]\()([^)\s]+)(\))")


def on_page_markdown(markdown, page, config, files, **kwargs):
    docs_dir = Path(config["docs_dir"]).resolve()
    root = docs_dir.parent
    repo_url = config["repo_url"].rstrip("/")
    page_dir = (docs_dir / page.file.src_path).parent

    def rewrite(match):
        target = match.group(2)
        if ":" in target or target.startswith("#"):
            return match.group(0)  # a URL, an address, or an anchor of this page
        path, _, fragment = target.partition("#")
        resolved = (page_dir / path).resolve()
        if resolved == docs_dir or docs_dir in resolved.parents:
            return match.group(0)  # a page of the site: MkDocs checks it
        if root != resolved and root not in resolved.parents:
            raise PluginError(f"{page.file.src_path}: link to {target} leaves the repository")
        if not resolved.exists():
            raise PluginError(f"{page.file.src_path}: link to {target}, which does not exist")
        kind = "tree" if resolved.is_dir() else "blob"
        url = f"{repo_url}/{kind}/main/{resolved.relative_to(root).as_posix()}"
        if fragment:
            url += "#" + fragment
        return match.group(1) + url + match.group(3)

    return LINK.sub(rewrite, markdown)
