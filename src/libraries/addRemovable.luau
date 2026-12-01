-- Adds an item to a list, and returns the function that takes it out again: the hooks of an
-- instance (`allow`, `beforeSave`), asked in the order they were added.
local LibraryTypes = require("./LibraryTypes")

local function addRemovable<T>(list: { T }, item: T): LibraryTypes.Cleanup
    table.insert(list, item)
    return function()
        local index = table.find(list, item)
        if index ~= nil then
            table.remove(list, index)
        end
    end
end

return addRemovable
