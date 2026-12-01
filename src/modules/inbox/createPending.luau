-- The observable state of a transfer (requirement A6): pending, then settled once as done, failed
-- or unresolved, with its result. A thread that awaits it is woken through `resume`, the thread
-- form of the injected `task.spawn` (requirement E12); an error in a listener goes to `raise`.
local InboxTypes = require("./InboxTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local createGate = require("../../libraries/createGate")
local safeRun = require("../../libraries/safeRun")

type Result = PlayerDataTypes.Result<nil>

-- Instantiated through a typed variable: one solver does not infer T from a field's type.
local createFlag: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<boolean> = createGate

local function createPending(
    id: string,
    resume: LibraryTypes.Resume,
    raise: (message: string) -> ()
): InboxTypes.PendingControl<nil>
    local arrived = createFlag(resume)
    local status: PlayerDataTypes.PendingStatus = "pending"
    local held: Result? = nil
    local listeners: { (result: Result) -> () } = {}

    local function call(listener: (result: Result) -> (), result: Result)
        local failure = safeRun(function()
            listener(result)
        end)
        if failure ~= nil then
            raise(failure.traceback)
        end
    end

    local function settle(settledAs: PlayerDataTypes.PendingStatus, result: Result)
        if status ~= "pending" or settledAs == "pending" then
            return
        end
        status = settledAs
        held = result
        local waiting = listeners
        listeners = {}
        arrived.open(true)
        for _, listener in waiting do
            call(listener, result)
        end
    end

    local function settled(listener: (result: Result) -> ()): LibraryTypes.Cleanup
        local result = held
        if result ~= nil then
            call(listener, result)
            return function() end
        end
        table.insert(listeners, listener)
        return function()
            local index = table.find(listeners, listener)
            if index ~= nil then
                table.remove(listeners, index)
            end
        end
    end

    local function await(): Result
        arrived.await()
        local result = held
        if result == nil then
            error("a pending was resumed before it settled", 0)
        end
        return result
    end

    local pending: PlayerDataTypes.Pending<nil> = {
        id = id,
        status = function(): PlayerDataTypes.PendingStatus
            return status
        end,
        result = function(): Result?
            return held
        end,
        await = await,
        settled = settled,
    }
    return { pending = pending, settle = settle }
end

return createPending
