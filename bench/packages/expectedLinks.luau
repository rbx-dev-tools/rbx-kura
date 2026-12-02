-- The link files the repository must hold: for each dependency a member declares on another,
-- `<member>/roblox_packages/<alias>.luau`, which loads the folder of that other member and exports
-- its types again. Pesde writes a file of the same name on install, so the requires of a module
-- are the same in the repository and in a game.
local PackageFormat = require("./PackageFormat")
local PackageTypes = require("./PackageTypes")
local fs = require("@lune/fs")
local linkText = require("./linkText")

local function expectedLinks(root: string, members: { PackageTypes.Member }): { PackageTypes.Link }
    local byName: { [string]: PackageTypes.Member } = {}
    for _, member in members do
        byName[member.manifest.name] = member
    end
    local links: { PackageTypes.Link } = {}
    for _, member in members do
        for _, dependency in member.manifest.dependencies do
            local target = byName[dependency.workspace]
            if target == nil then
                error(`{member.folder} depends on {dependency.workspace}, which is no member`, 0)
            end
            local lib = target.manifest.lib or "init.luau"
            -- From `<member>/roblox_packages/`, up to the root, then down to the target's folder.
            local _, depth = string.gsub(member.folder, "/", "")
            local up = string.rep("../", depth + 2)
            local entry = fs.readFile(`{root}/{target.folder}/{lib}`)
            table.insert(links, {
                path = `{member.folder}/{PackageFormat.LINKS}/{dependency.alias}.luau`,
                text = linkText(up .. target.folder, entry),
            })
        end
    end
    return links
end

return expectedLinks
