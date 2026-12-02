-- Types of the packages of the workspace (docs/installation.md): what `readManifest` reads of a
-- `pesde.toml`, and the link files a module requires its dependencies through.

-- One dependency of a package on another member of the workspace: `Alias = { workspace = "..." }`.
export type Dependency = { alias: string, workspace: string }

-- What the checks read of a `pesde.toml`: the name, the lib file and the workspace dependencies.
export type Manifest = { name: string, lib: string?, dependencies: { Dependency } }

-- A member of the workspace: its folder and its manifest.
export type Member = { folder: string, manifest: Manifest }

-- A link file as pesde writes it in `roblox_packages/` (the repository holds the same file,
-- pointing at the member's folder, so the bench runs without an install): its path and text.
export type Link = { path: string, text: string }

return nil
