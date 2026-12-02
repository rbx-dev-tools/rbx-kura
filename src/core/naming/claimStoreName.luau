-- The data store a module keeps keys of its own in (`host.storeName`, N3): the name the game chose
-- for it in the module's configuration, used as is, or `<storeName>.<kind>` (`buildName`).
-- `claimed` holds every module store named so far on the instance, name to kind, so a chosen
-- name that is the name of another store of the instance raises at the creation of the module,
-- as `resolveContext` refuses one in `storeNames`, and so does a name over 50 characters.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local storeOf = require("./storeOf")

local function claimStoreName(
    context: NamingTypes.Context,
    claimed: { [string]: string },
    kind: string,
    chosen: string?,
    isStudio: boolean
): string
    if string.match(kind, NamingFormat.PART_PATTERN) == nil then
        error(`the store kind "{kind}" may only hold letters, digits, underscores and dashes`, 0)
    end
    local name: string
    if chosen ~= nil then
        if type(chosen) ~= "string" or string.match(chosen, NamingFormat.PART_PATTERN) == nil then
            error(`the store name chosen for "{kind}" may only hold letters, digits, underscores and dashes`, 0)
        elseif #chosen > NamingFormat.MAX_STORE_LENGTH then
            error(`the store name "{chosen}" chosen for "{kind}" is over {NamingFormat.MAX_STORE_LENGTH} characters`, 0)
        end
        name = chosen
    else
        name = buildName(context, kind, nil, isStudio).store
    end
    local owner = claimed[name]
    if owner == nil then
        -- The stores of the core: the main one and those `storeNames` names.
        if name == context.storeName then
            owner = "storeName"
        end
        for _, coreKind in NamingFormat.CHOSEN_KINDS do
            if name == storeOf(context, coreKind) then
                owner = `storeNames.{coreKind}`
            end
        end
    end
    if owner ~= nil and owner ~= kind then
        error(
            `the store name "{name}" chosen for "{kind}" is already the store of {owner}: every store needs a name of its own`,
            0
        )
    end
    claimed[name] = kind
    return name
end

return claimStoreName
