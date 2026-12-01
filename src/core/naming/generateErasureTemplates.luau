-- Every template a game declares for Roblox's automatic erasure (N6, X5, design 29.3): the key
-- templates of the profiles (`erasurePatterns`), and one data store template per store of players
-- the manifest lists and per tester name, `<game>.own.<env>.v<n>[.t<tester>].u{UserId}`, which
-- names the store of every slot and member record of a player whatever their names (N7). Raises
-- past the 100 templates an experience may declare (requirements, section 0). Pure: `manifest`
-- is the value of the manifest key as stored.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local erasurePatterns = require("./erasurePatterns")
local parseName = require("./parseName")

-- A user id `buildName` writes as one digit, replaced by the token of the erasure settings.
local MARKER_USER_ID = 0

local function generateErasureTemplates(manifest: unknown, testers: { string }?): NamingTypes.ErasureTemplates
    local keys = erasurePatterns(manifest, testers)
    -- The empty name stands for no tester.
    local variants: { string } = { "" }
    local names: { string } = testers or {}
    for _, tester in names do
        table.insert(variants, tester)
    end
    local stores: { string } = {}
    local marker = NamingFormat.SEPARATOR .. NamingFormat.PLAYER_PREFIX .. string.format("%d", MARKER_USER_ID)
    for _, pattern in keys do
        local context = parseName({ store = pattern.store, key = NamingFormat.PLAYER_PREFIX .. "1" })
        if context == nil then
            continue
        end
        for _, tester in variants do
            context.tester = if tester ~= "" then tester else nil
            local slot: NamingTypes.Subject = { kind = "slot", userId = MARKER_USER_ID, slot = "x" }
            local store = buildName(context, NamingFormat.OWN_KIND, slot).store
            -- `buildName` writes the user id last: the marker is the end of the name.
            local template = string.sub(store, 1, #store - #marker)
                .. NamingFormat.SEPARATOR
                .. NamingFormat.PLAYER_PREFIX
                .. NamingFormat.USER_ID_TOKEN
            if table.find(stores, template) == nil then
                table.insert(stores, template)
            end
        end
    end
    table.sort(stores)
    local count = #keys + #stores
    if count > NamingFormat.MAX_ERASURE_TEMPLATES then
        error(
            `the erasure templates of this game number {count}, over the {NamingFormat.MAX_ERASURE_TEMPLATES} `
                .. "an experience may declare: drop old data versions from the manifest, or tester names",
            0
        )
    end
    return { keys = keys, stores = stores }
end

return generateErasureTemplates
