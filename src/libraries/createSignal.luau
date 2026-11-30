-- A signal: `connect(listener)` returns its cleanup, `fire(...)` calls every listener in the order
-- they connected. A listener that throws does not stop the others: its error goes to `raise`.
local LibraryTypes = require("./LibraryTypes")

local function createSignal<T...>(raise: (message: string) -> ()): LibraryTypes.Signal<T...>
    local listeners: { (T...) -> () } = {}

    local function connect(listener: (T...) -> ()): LibraryTypes.Cleanup
        table.insert(listeners, listener)
        return function()
            local index = table.find(listeners, listener)
            if index ~= nil then
                table.remove(listeners, index)
            end
        end
    end

    local function fire(...: T...)
        for _, listener in table.clone(listeners) do
            -- Each listener runs in its own thread: one that throws or yields does not stop the others.
            local thread = coroutine.create(listener)
            local ok, problem = coroutine.resume(thread, ...)
            if not ok then
                raise(debug.traceback(thread, tostring(problem)))
            end
        end
    end

    return { connect = connect, fire = fire }
end

return createSignal
