-- Declares a slice that left the game (requirement S6, design 30.2): its key, its codecs and its
-- steps, so a load can still bring its stored value to where the moves that read it take it, the
-- label "retired" after its last step. It has no default and no handle, and is never created. Raises
-- as `declareSlice` does on a key used twice, a codec that is neither one codec nor a list of them,
-- a migration list that fails the checks of one declaration, or a declaration after the seal.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")
local checkNewKey = require("./checkNewKey")
local checkSteps = require("./checkSteps")
local codecList = require("./codecList")

local function declareRetired(
    registry: SliceTypes.Registry,
    definition: PlayerDataTypes.RetiredSliceDefinition,
    site: string?
): SliceTypes.Retired
    local key = definition.key
    local fields: { [unknown]: unknown } = asTable(definition) or {}
    for name in fields do
        if name ~= "key" and name ~= "codec" and name ~= "migrations" and name ~= "kind" then
            error(
                `the retired slice "{tostring(key)}" has the field "{tostring(name)}": it takes key, kind, codec and migrations`,
                0
            )
        end
    end
    checkNewKey(registry, key, site)
    local retired: SliceTypes.Retired = {
        key = key,
        kind = definition.kind,
        site = site,
        migrations = checkSteps(key, definition.migrations),
        codecs = codecList(key, definition.codec),
    }
    local byKey = registry.retired or {}
    local order = registry.retiredOrder or {}
    byKey[key] = retired
    table.insert(order, key)
    registry.retired = byKey
    registry.retiredOrder = order
    return retired
end

return declareRetired
