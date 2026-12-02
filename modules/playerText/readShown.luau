-- What the cache of a server knows of a text for one viewer (design 25): the string to show, a
-- failure too recent to ask the filter again, or nothing. An entry older than `cacheSeconds`, or a
-- failure older than `FAILURE_RETRY_SECONDS`, is dropped here, so the next show filters again.
local PlayerTextFormat = require("./PlayerTextFormat")
local PlayerTextTypes = require("./PlayerTextTypes")

local function readShown(state: PlayerTextTypes.State, key: string, viewer: string): (PlayerTextTypes.Known, string?)
    local filtered = state.cache[key]
    if filtered == nil then
        return "missing", nil
    end
    local now = state.clock()
    local age = now - filtered.at
    if age >= state.cacheSeconds or (filtered.result == nil and age >= PlayerTextFormat.FAILURE_RETRY_SECONDS) then
        state.cache[key] = nil
        local index = table.find(state.order, key)
        if index ~= nil then
            table.remove(state.order, index)
        end
        return "missing", nil
    elseif filtered.result == nil then
        return "failed", nil
    end
    local shown = filtered.shown[viewer]
    if shown ~= nil then
        return "shown", shown
    end
    local refusedAt = filtered.refused[viewer]
    if refusedAt ~= nil and now - refusedAt < PlayerTextFormat.FAILURE_RETRY_SECONDS then
        return "failed", nil
    end
    return "missing", nil
end

return readShown
