# Two looks for the documentation site (throwaway comparison)

Not merged into main. Both prototypes serve the same pages; only the tool and the look differ.

- `home-a.md`, `home-b.md`: the new home page, the same text written for each tool.
- `a-vitepress/`: VitePress 1.6.4, default theme and one brand colour. `npm install`, then
  `npm run build` (runs `prepare.mjs`, which copies `docs/` to `content/` and converts the
  Material syntax of the copy) and `npm run preview`.
- `b-material/`: stock MkDocs Material 9.8.2 reading `docs/` in place, one brand colour, a logo
  icon, and `home_page.py`, a hook that serves `home-b.md` for `docs/index.md`. From this
  folder: `mkdocs build --strict`.
