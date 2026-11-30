-- `table.remove` for a draft: Luau's own reads the proxy's raw length, 0, and silently removes
-- nothing. Works on a plain table too.
local markModified = require("./markModified")
local stateOf = require("./stateOf")

local function remove<V>(list: { V }, index: number): V?
    local state = stateOf(list)
    if state == nil then
        return table.remove(list, index)
    end
    markModified(state)
    -- markModified made the copy; the cast gives it back the element type of the { V } it copies.
    return table.remove((state.current :: any) :: { V }, index)
end

return remove
