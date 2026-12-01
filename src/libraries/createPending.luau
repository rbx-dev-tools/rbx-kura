-- The observable state of something that crosses a key (requirement A6), a transfer or a
-- transaction, for the module that makes it: pending, then settled once as done, failed or
-- unresolved, with its result. A thread that awaits it is woken through `resume`, the thread
-- form of the injected `task.spawn` (requirement E12); an error in a listener goes to `raise`.
local LibraryTypes = require("./LibraryTypes")
local PlayerDataTypes = require("../PlayerDataTypes")
local createGate = require("./createGate")
local createSignal = require("./createSignal")

type Result = PlayerDataTypes.Result<nil>

-- Instantiated through a typed variable: one solver does not infer T from a field's type.
local createFlag: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<boolean> = createGate
local createSettledSignal: (raise: (message: string) -> (), yielded: ((message: string) -> ())?) -> LibraryTypes.Signal<Result> =
    createSignal

local function createPending(
    id: string,
    resume: LibraryTypes.Resume,
    raise: (message: string) -> ()
): PlayerDataTypes.PendingControl<nil>
    local arrived = createFlag(resume)
    local status: PlayerDataTypes.PendingStatus = "pending"
    local held: Result? = nil
    -- Each listener is called once, by the settle or at once when it came after.
    local settledSignal = createSettledSignal(raise, nil)

    local function settle(settledAs: PlayerDataTypes.PendingStatus, result: Result)
        if status ~= "pending" or settledAs == "pending" then
            return
        end
        status = settledAs
        held = result
        arrived.open(true)
        settledSignal.fire(result)
    end

    local function settled(listener: (result: Result) -> ()): LibraryTypes.Cleanup
        local result = held
        local connected = settledSignal.once(listener)
        if result ~= nil then
            settledSignal.fire(result)
        end
        return connected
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
