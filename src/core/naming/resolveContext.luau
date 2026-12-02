-- The naming context of this server, decided once at start (N3): the store name the game gives,
-- used as is, and the names it chose for the stores derived from it (`storeNames`). Raises on a
-- store name that is missing or holds a character a name cannot; and on a chosen name that is not
-- one, names a kind the game cannot name, or is the name of another store of the instance. The
-- lengths are checked once the kinds are known (`checkDerivedNames`).
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local asTable = require("../../libraries/asTable")

local function readNames(value: unknown, storeName: string): NamingTypes.StoreNames?
    if value == nil then
        return nil
    end
    local entries = asTable(value)
    if entries == nil then
        error("storeNames must be a table: { world = ..., quarantine = ..., own = ... }", 0)
    end
    local kinds = table.concat(NamingFormat.CHOSEN_KINDS, ", ")
    -- Every name of the instance so far, to the kind it names: no two stores may share one.
    local taken: { [string]: string } = { [storeName] = "storeName" }
    local names: NamingTypes.StoreNames = {}
    for kind, chosen in entries do
        if type(kind) ~= "string" or table.find(NamingFormat.CHOSEN_KINDS, kind) == nil then
            error(`storeNames: "{tostring(kind)}" is not a store the core names; known here: {kinds}`, 0)
        end
        if type(chosen) ~= "string" or string.match(chosen, NamingFormat.PART_PATTERN) == nil then
            error(
                `storeNames.{kind} must be a name of letters, digits, underscores and dashes, got {tostring(chosen)}`,
                0
            )
        end
        local other = taken[chosen]
        if other ~= nil then
            local what = if other == "storeName" then "storeName" else `storeNames.{other}`
            error(`storeNames.{kind} is "{chosen}", the name of {what}: every store needs a name of its own`, 0)
        end
        taken[chosen] = kind
        if kind == NamingFormat.WORLD_KIND then
            names.world = chosen
        elseif kind == NamingFormat.QUARANTINE_KIND then
            names.quarantine = chosen
        else
            names.own = chosen
        end
    end
    return names
end

local function resolveContext(storeName: unknown, storeNames: unknown): NamingTypes.Context
    if type(storeName) ~= "string" then
        error("storeName is required: the name of the data store of this instance, used as is", 0)
    end
    if string.match(storeName, NamingFormat.PART_PATTERN) == nil then
        error(`the store name "{storeName}" may only hold letters, digits, underscores and dashes`, 0)
    end
    return { storeName = storeName, names = readNames(storeNames, storeName) }
end

return resolveContext
