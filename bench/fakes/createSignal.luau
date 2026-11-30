-- An engine signal (RBXScriptSignal): `Connect`, `Once`, `Wait`, and `Fire` for the fake that owns
-- it. Each listener runs in its own thread, started through `start` (the server's `task.spawn`).
-- Listeners belong to library code and take whatever the signal carries, hence `any`.
export type SignalConnection = { Connected: boolean, Disconnect: (self: any) -> () }

export type Signal = {
    Connect: (self: Signal, listener: (...any) -> ()) -> SignalConnection,
    Once: (self: Signal, listener: (...any) -> ()) -> SignalConnection,
    Wait: (self: Signal) -> ...any,
    Fire: (self: Signal, ...any) -> (),
}

local function createSignal(start: (target: (...any) -> (), ...any) -> ()): Signal
    local listeners: { (...any) -> () } = {}
    local signal = {}

    function signal.Connect(_: Signal, listener: (...any) -> ())
        table.insert(listeners, listener)
        local connection = { Connected = true }
        function connection.Disconnect(self: any)
            self.Connected = false
            local index = table.find(listeners, listener)
            if index then
                table.remove(listeners, index)
            end
        end
        return connection
    end

    function signal.Once(self: Signal, listener: (...any) -> ())
        local held: SignalConnection? = nil
        local connection = self:Connect(function(...: any)
            if held ~= nil then
                held:Disconnect()
            end
            listener(...)
        end)
        held = connection
        return connection
    end

    function signal.Wait(self: Signal): ...any
        local co = coroutine.running()
        self:Once(function(...: any)
            coroutine.resume(co, ...)
        end)
        return coroutine.yield()
    end

    function signal.Fire(_: Signal, ...: any)
        for _, listener in table.clone(listeners) do
            start(listener, ...)
        end
    end

    return signal
end

return createSignal
