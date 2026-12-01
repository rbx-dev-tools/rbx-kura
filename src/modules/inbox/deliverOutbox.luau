-- Starts the delivery loop of a held source, or wakes the one that runs (design 11.3, the
-- sweeper of the owner). One loop per session: it passes over the outbox, sleeps until the next
-- try is due or a save of this server wakes it, and stops when the outbox has nothing it can
-- deliver or the session ended. Never yields: the loop runs in its own thread.
local InboxTypes = require("./InboxTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local createGate = require("../../libraries/createGate")
local deliverRound = require("./deliverRound")

-- Instantiated through a typed variable: one solver does not infer T from a field's type.
local createWake: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<boolean> = createGate

local function run(state: InboxTypes.State, source: InboxTypes.Source)
    local host = state.host
    local services = host.services
    while host.isHeld(source.session) do
        source.stirred = false
        local remaining, progressed, wait = deliverRound(state, source)
        if not remaining then
            break
        end
        if not progressed and not source.stirred then
            local wake = createWake(services.tasks.resume)
            source.wake = wake
            wake.awaitFor(services.tasks.delay, wait)
            if source.wake == wake then
                source.wake = nil
            end
        end
    end
    source.running = false
end

local function deliverOutbox(state: InboxTypes.State, source: InboxTypes.Source)
    source.stirred = true
    if source.running then
        local wake = source.wake
        if wake ~= nil then
            source.wake = nil
            wake.open(true)
        end
        return
    end
    source.running = true
    state.host.services.tasks.spawn(function()
        run(state, source)
    end)
end

return deliverOutbox
