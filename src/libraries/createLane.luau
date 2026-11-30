-- One lane: at most one call in flight and one queued (design 6.4). A request made while a call
-- is in flight joins the queued call, and `merge` says what the two become: a queued save and a
-- release coalesce into the release. Nothing removes a queued request.
--
-- `perform` runs when the call leaves, so whoever performs takes its snapshot then, not when the
-- request was made: two requests with no wait between them are served by one call.
local LibraryTypes = require("./LibraryTypes")
local createGate = require("./createGate")

type Queued<K, R> = { kind: K, gate: LibraryTypes.Gate<R> }

local function createLane<K, R>(
    spawn: (fn: () -> ()) -> (),
    raise: (message: string) -> (),
    perform: (kind: K) -> R,
    merge: (queued: K, asked: K) -> K
): LibraryTypes.Lane<K, R>
    -- Instantiated through a typed variable: one solver does not infer T from a field's type.
    local createResultGate: (raise: (message: string) -> ()) -> LibraryTypes.Gate<R> = createGate
    local running = false
    local queued: Queued<K, R>? = nil

    local function run(first: Queued<K, R>)
        local current: Queued<K, R>? = first
        while current ~= nil do
            local result = perform(current.kind)
            local served = current
            current = queued
            queued = nil
            if current == nil then
                running = false
            end
            served.gate.open(result)
        end
    end

    local function ask(kind: K): LibraryTypes.Gate<R>
        local waiting = queued
        if running and waiting ~= nil then
            waiting.kind = merge(waiting.kind, kind)
            return waiting.gate
        end
        local entry: Queued<K, R> = { kind = kind, gate = createResultGate(raise) }
        if running then
            queued = entry
            return entry.gate
        end
        running = true
        spawn(function()
            run(entry)
        end)
        return entry.gate
    end

    return {
        ask = ask,
        busy = function(): boolean
            return running
        end,
    }
end

return createLane
