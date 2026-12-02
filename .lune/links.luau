-- Writes the link files of the workspace (docs/installation.md): `lune run links`. Each module
-- requires its dependencies as `roblox_packages/<alias>`, the file pesde writes on install; the
-- repository holds the same files pointing at the folders of the workspace, so the specs and the
-- bench run with no install. `lune run links -- --check` writes nothing and exits with 1 when a
-- file differs (the spec `bench/packages/expectedLinks.spec` checks the same). Run it again after
-- a change of a `pesde.toml` or of the types an entry exports; `pesde install` in the repository
-- replaces these files with links into its own copies, and this script puts them back.
local expectedLinks = require("../bench/packages/expectedLinks")
local fs = require("@lune/fs")
local listMembers = require("../bench/packages/listMembers")
local process = require("@lune/process")

local check = table.find(process.args, "--check") ~= nil
local differ = 0
for _, link in expectedLinks(".", listMembers(".")) do
    local current = if fs.isFile(link.path) then fs.readFile(link.path) else nil
    if current ~= link.text then
        differ += 1
        if check then
            print(`differs: {link.path}`)
        else
            local folder = string.match(link.path, "^(.*)/[^/]+$")
            if folder ~= nil and not fs.isDir(folder) then
                fs.writeDir(folder)
            end
            fs.writeFile(link.path, link.text)
            print(`wrote {link.path}`)
        end
    end
end
if check and differ > 0 then
    process.exit(1)
end
print(`{differ} link file(s) {if check then "differ" else "written"}`)
