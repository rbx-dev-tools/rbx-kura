-- `table.insert` for a draft: Luau's own writes raw and raises on the frozen proxy. Works on a
-- plain table too, so an operation can use it everywhere.
local markModified = require("./markModified")
local stateOf = require("./stateOf")

local function insert<V>(list: { V }, value: V)
    local state = stateOf(list)
    if state == nil then
        table.insert(list, value)
        return
    end
    markModified(state)
    -- markModified made the copy; the cast gives it back the element type of the { V } it copies.
    table.insert((state.current :: any) :: { V }, value)
end

return insert
