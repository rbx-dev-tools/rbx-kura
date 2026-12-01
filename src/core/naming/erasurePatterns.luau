-- The key patterns a game declares for Roblox's automatic erasure (N6, X5): every store of
-- players the manifest lists, in every environment and data version (N5), with the key
-- `u{UserId}`, and `u{UserId}.t<tester>` for each tester name the game isolates (N4). A record is
-- the only key that holds one player's data: deposits and transfers go into the target's record,
-- and the decision key of a transaction holds no game data (T2), so it has no pattern and the
-- webhook path of X5 looks for it. Pure: `manifest` is the value of the manifest key as stored.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local asTable = require("../../libraries/asTable")
local parseName = require("./parseName")

-- The key of `buildName` for a player, with the placeholder of the erasure settings in place of
-- the user id; the spec checks every key `buildName` writes matches one.
local USER_ID = "{UserId}"

local function erasurePatterns(manifest: unknown, testers: { string }?): { NamingTypes.Name }
    local keys = { NamingFormat.PLAYER_PREFIX .. USER_ID }
    local names: { string } = testers or {}
    for _, tester in names do
        if string.match(tester, NamingFormat.PART_PATTERN) == nil then
            error(`the tester "{tester}" may only hold letters, digits, underscores and dashes`, 0)
        end
        table.insert(
            keys,
            NamingFormat.PLAYER_PREFIX .. USER_ID .. NamingFormat.SEPARATOR .. NamingFormat.TESTER_PREFIX .. tester
        )
    end

    local stores: { string } = {}
    local fields = asTable(manifest)
    local byEnvironment: { [unknown]: unknown } = (if fields ~= nil then asTable(fields.names) else nil) or {}
    for _, listed in byEnvironment do
        local inEnvironment: { [unknown]: unknown } = asTable(listed) or {}
        for store, present in inEnvironment do
            if type(store) == "string" and present == true and table.find(stores, store) == nil then
                -- A store of players: the one kind whose keys name a user id.
                local _, kind = parseName({ store = store, key = NamingFormat.PLAYER_PREFIX .. "1" })
                if kind == NamingFormat.PLAYER_KIND then
                    table.insert(stores, store)
                end
            end
        end
    end
    table.sort(stores)

    local patterns: { NamingTypes.Name } = {}
    for _, store in stores do
        for _, key in keys do
            table.insert(patterns, { store = store, key = key })
        end
    end
    return patterns
end

return erasurePatterns
