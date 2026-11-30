-- Adds an item to the list kept under a key, and returns the function that takes it out again.
local LibraryTypes = require("./LibraryTypes")

local function addToList<T>(lists: { [string]: { T } }, key: string, item: T): LibraryTypes.Cleanup
    local list = lists[key]
    if list == nil then
        list = {}
        lists[key] = list
    end
    table.insert(list, item)
    return function()
        local kept = lists[key]
        local index = if kept then table.find(kept, item) else nil
        if kept ~= nil and index ~= nil then
            table.remove(kept, index)
        end
    end
end

return addToList
