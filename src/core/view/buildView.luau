-- The `View` a game is handed (requirement A17): what it says of the record, and `read`, which
-- gives each slice its type back from the handle it is given.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("../slices/SliceTypes")

local function buildView(
    registry: SliceTypes.Registry,
    exists: boolean,
    held: boolean,
    data: { [string]: unknown },
    info: PlayerDataTypes.RecordInfo?
): PlayerDataTypes.View
    local view: PlayerDataTypes.View = {
        exists = exists,
        held = held,
        info = info,
        read = function<T>(slice: PlayerDataTypes.Slice<T>): T?
            if registry.slices[slice.key] == nil then
                error(`the slice "{slice.key}" was not declared on this instance`, 2)
            end
            -- The value was decoded and checked against the declaration this handle came from: a T.
            return (data[slice.key] :: unknown) :: T?
        end,
    }
    return view
end

return buildView
