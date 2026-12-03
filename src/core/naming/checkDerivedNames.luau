-- The lengths of every store name an instance derives from its naming context, checked at
-- creation (N3): the main store, the world and quarantine stores. Raises once, naming every name
-- over the 50 characters of a data store name and the option that shortens it, so a game finds
-- out at `createStore` and never at its first quarantine.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local storeOf = require("./storeOf")

local function checkDerivedNames(context: NamingTypes.Context)
    local tooLong: { string } = {}
    if #context.storeName > NamingFormat.MAX_STORE_LENGTH then
        table.insert(tooLong, `"{context.storeName}" (shorten storeName)`)
    end
    for _, kind in NamingFormat.CHOSEN_KINDS do
        local name = storeOf(context, kind)
        if #name > NamingFormat.MAX_STORE_LENGTH then
            table.insert(tooLong, `"{name}" (choose a shorter storeNames.{kind}, or shorten storeName)`)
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
