-- Makes a draft of a table: an empty frozen proxy whose metatable reads and writes through its
-- state. Its raw content is the state alone, behind a metatable that raises on any field the
-- state lacks, so a `pairs` loop that reads a value raises rather than seeing nothing.
--
-- Luau refuses to freeze a table whose metatable is locked (`__metatable`), and `setmetatable`
-- refuses a frozen table, so a draft cannot have both. It is frozen, so `rawset`, `table.insert`,
-- `table.sort` and `table.clear` raise; `table.clone` of it is caught by stateOf instead.
local DraftFormat = require("./DraftFormat")
local DraftTypes = require("./DraftTypes")

local misuse = table.freeze({
    __index = function()
        error(DraftFormat.MISUSE, 2)
    end,
})

local function createDraft(
    base: DraftTypes.Table,
    parent: DraftTypes.State | false,
    scope: DraftTypes.Scope
): DraftTypes.Table
    local state: DraftTypes.State = {
        base = base,
        current = base,
        copied = false,
        modified = false,
        parent = parent,
        scope = scope,
        revoked = false,
        final = base,
        finished = false,
        proxy = base, -- replaced by the proxy just below
    }
    local proxy: DraftTypes.Table = {}
    proxy[DraftFormat.STATE] = state
    state.proxy = proxy
    setmetatable(state :: any, misuse) -- the two solvers type a metatable-carrying State differently
    table.insert(scope.states, state)
    scope.created += 1
    setmetatable(proxy :: any, scope.metatable) -- the old solver will not take a Table as a metatable
    table.freeze(proxy)
    return proxy
end

return createDraft
