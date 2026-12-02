-- The lengths of every store name an instance derives from its naming context, checked at
-- creation (N3, N7): the main store, the world and quarantine stores, and, when the instance
-- declares kinds of records, the longest store of a player's own records, with the longest user id (`LONGEST_USER_ID`). Raises once,
-- naming every name over the 50 characters of a data store name and the option that shortens it,
-- so a game finds out at `createStore` and never at its first quarantine or its first slot.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local storeOf = require("./storeOf")

local function checkDerivedNames(context: NamingTypes.Context, usesOwn: boolean)
    local separator = NamingFormat.SEPARATOR
    local userPart = separator .. NamingFormat.PLAYER_PREFIX .. string.format("%d", NamingFormat.LONGEST_USER_ID)
    local tooLong: { string } = {}
    if #context.storeName > NamingFormat.MAX_STORE_LENGTH then
        table.insert(tooLong, `"{context.storeName}" (shorten storeName)`)
    end
    for _, kind in NamingFormat.CHOSEN_KINDS do
        if kind ~= NamingFormat.OWN_KIND or usesOwn then
            local name = storeOf(context, kind)
            local hint = `choose a shorter storeNames.{kind}, or shorten storeName`
            if kind == NamingFormat.OWN_KIND then
                -- The longest a player's own store gets: a twelve-digit user id.
                name ..= userPart
            end
            if #name > NamingFormat.MAX_STORE_LENGTH then
                table.insert(tooLong, `"{name}" ({hint})`)
            end
        end
    end
    if #tooLong > 0 then
        error(
            `the store name "{context.storeName}" derives names over {NamingFormat.MAX_STORE_LENGTH} characters,`
                .. ` the longest a data store name may be: {table.concat(tooLong, "; ")}`,
            0
        )
    end
end

return checkDerivedNames
