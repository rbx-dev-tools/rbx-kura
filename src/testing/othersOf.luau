-- The numbers every other slice of the same kind of record is written at by this build, for the
-- `others` of a `v<m>.json` file (design 30.8): a live slice at the end of both its lists, a
-- retired one at one above its migration list with no serializer, as `prepareLoad` gives them with
-- `rollout = "atOnce"`. A slice that records of `kind` do not hold is not listed (N7).
local NamingTypes = require("../core/naming/NamingTypes")
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local holdsSlice = require("../core/slices/holdsSlice")
local listsOf = require("../core/slices/listsOf")
local sliceKeys = require("./sliceKeys")

local function othersOf(
    registry: SliceTypes.Registry,
    key: string,
    kind: NamingTypes.RecordKind
): { [string]: TestingTypes.OtherNumbers }
    local others: { [string]: TestingTypes.OtherNumbers } = {}
    for _, other in sliceKeys(registry) do
        local lists = listsOf(registry, other)
        if other == key or lists == nil or not holdsSlice(lists.kind, kind) then
            continue
        end
        local retired = registry.slices[other] == nil
        others[other] = {
            version = #lists.migrations + (if retired then 1 else 0),
            serializer = if retired then 0 else #lists.serializers,
        }
    end
    return others
end

return othersOf
