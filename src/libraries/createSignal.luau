-- A signal: `connect(listener)` returns its cleanup, `once(listener)` connects for the next fire
-- only, and `fire(...)` calls every listener in the order they connected. A listener disconnected
-- by another during a fire is not called by that fire.
--
-- A listener that throws does not stop the others: its error goes to `raise` with its stack. Each
-- listener runs in a thread of its own, and its error is caught inside that thread, so one raised
-- after the listener yielded and was resumed later reaches `raise` too.
--
-- With `yielded`, the listeners must not yield (A12): for the signals of the library, whose
-- listeners run synchronously with the change they tell. A listener still suspended after its
-- first resume is reported there with its stack, and its thread is closed (`callGame`): the rest
-- of it never runs. Without it, a listener may yield and goes on when whoever resumes it does.
local LibraryTypes = require("./LibraryTypes")
local callGame = require("./callGame")
local failureVerb = require("./failureVerb")
local safeCall = require("./safeCall")

type Connection<T...> = { listener: (T...) -> (), connected: boolean }

local function createSignal<T...>(
    raise: (message: string) -> (),
    yielded: ((message: string) -> ())?
): LibraryTypes.Signal<T...>
    local connections: { Connection<T...> } = {}

    local function connect(listener: (T...) -> ()): LibraryTypes.Cleanup
        local connection: Connection<T...> = { listener = listener, connected = true }
        table.insert(connections, connection)
        return function()
            connection.connected = false
            local index = table.find(connections, connection)
            if index ~= nil then
                table.remove(connections, index)
            end
        end
    end

    local function once(listener: (T...) -> ()): LibraryTypes.Cleanup
        local disconnect: LibraryTypes.Cleanup = function() end
        local function first(...: T...)
            disconnect()
            listener(...)
        end
        disconnect = connect(first)
        return disconnect
    end

    local function call(listener: (T...) -> (), ...: T...)
        local report = yielded
        if report ~= nil then
            local failure = callGame(true, listener, ...)
            if failure ~= nil then
                local message = `a listener {failureVerb(failure.kind)}: {failure.traceback}`
                if failure.kind == "Yielded" then
                    report(message)
                else
                    raise(message)
                end
            end
            return
        end
        local thread = coroutine.create(function(...: T...)
            local failure = safeCall(listener, ...)
            if failure ~= nil then
                raise(failure.traceback)
            end
        end)
        coroutine.resume(thread, ...)
    end

    local function fire(...: T...)
        for _, connection in table.clone(connections) do
            if connection.connected then
                call(connection.listener, ...)
            end
        end
    end

    return { connect = connect, once = once, fire = fire }
end

return createSignal
