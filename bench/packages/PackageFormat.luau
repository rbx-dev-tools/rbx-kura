-- Constants of the packages of the workspace (docs/installation.md).
return table.freeze({
    -- Where the members of the workspace are, as `workspace_members` of the root `pesde.toml`
    -- says: the core, then one folder per module.
    CORE = "src",
    MODULES = "modules",
    MANIFEST = "pesde.toml",
    -- The folder a package finds its dependencies in, one `<alias>.luau` per dependency.
    LINKS = "roblox_packages",
    -- The first line of a link file of the repository. An install by pesde replaces the file
    -- with its own, pointing into the installed copy.
    LINK_HEADER = "-- The dependency of the same name, as pesde links it (`lune run links` writes this file).",
})
