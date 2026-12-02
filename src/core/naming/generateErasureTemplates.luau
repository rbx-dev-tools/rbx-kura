-- Every template a game declares for Roblox's automatic erasure (N6, X5, design 29.3): the key
-- templates of the profiles (`erasurePatterns`), and one data store template per store name of
-- players, `<storeName>.own.u{UserId}`, which names the store of every slot and member record of a
-- player whatever their names (N7). A store name the game gave chosen names (`storeNames`) is
-- passed with them in `chosen`, by store name: its template starts with the chosen `own`. Raises
-- past the 100 templates an experience may declare (requirements, section 0). Pure.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local erasurePatterns = require("./erasurePatterns")

-- A user id `buildName` writes as one digit, replaced by the token of the erasure settings.
local SAMPLE_USER_ID = 0

local function generateErasureTemplates(
    storeNames: { string },
    chosen: { [string]: NamingTypes.StoreNames }?
): NamingTypes.ErasureTemplates
    local keys = erasurePatterns(storeNames)
    local stores: { string } = {}
    local sample = NamingFormat.SEPARATOR .. NamingFormat.PLAYER_PREFIX .. string.format("%d", SAMPLE_USER_ID)
    for _, pattern in keys do
        -- The names the game chose with that store name: its own store may not be `<storeName>.own`.
        local context: NamingTypes.Context = {
            storeName = pattern.store,
            names = if chosen ~= nil then chosen[pattern.store] else nil,
        }
        local slot: NamingTypes.Subject = { kind = "slot", userId = SAMPLE_USER_ID, slot = "x" }
        local store = buildName(context, NamingFormat.OWN_KIND, slot).store
        -- `buildName` writes the user id last: the sample is the end of the name.
        local template = string.sub(store, 1, #store - #sample)
            .. NamingFormat.SEPARATOR
            .. NamingFormat.PLAYER_PREFIX
            .. NamingFormat.USER_ID_TOKEN
        if table.find(stores, template) == nil then
            table.insert(stores, template)
        end
    end
    table.sort(stores)
    local count = #keys + #stores
    if count > NamingFormat.MAX_ERASURE_TEMPLATES then
        error(
            `the erasure templates of this game number {count}, over the {NamingFormat.MAX_ERASURE_TEMPLATES} `
                .. "an experience may declare: drop store names no record lives in any more",
            0
        )
    end
    return { keys = keys, stores = stores }
end

return generateErasureTemplates
