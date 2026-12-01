-- The typed handle of a declared slice (requirements A2, A16): its key, its default, and every call
-- that takes a function of the slice's data. Those calls live on the handle because there T is
-- already known, so Luau types the parameters of the function the game writes with no annotation,
-- under both solvers; as generics of a call on the instance, neither solver infers them (design
-- 9.4).
--
-- The registries keep declarations with their types erased. Every cast in this file is that one
-- step, in one direction or the other, and each value that comes back was checked at run time
-- against the declaration this handle came from.
local ControlTypes = require("../control/ControlTypes")
local OperationTypes = require("../operations/OperationTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local addAllowHook = require("./addAllowHook")
local addToList = require("../../libraries/addToList")
local callerSite = require("../../libraries/callerSite")
local carryData = require("../../libraries/carryData")
local carryTypes = require("../../libraries/carryTypes")
local checkNames = require("../control/checkNames")
local declareOperation = require("../operations/declareOperation")
local declareTotal = require("../slices/declareTotal")
local declareUniques = require("../slices/declareUniques")
local observeSlice = require("./observeSlice")
local turnOnMarkers = require("../operations/turnOnMarkers")
local update = require("./update")

type Id = PlayerDataTypes.Id
type Result<R> = PlayerDataTypes.Result<R>
type Cleanup = PlayerDataTypes.Cleanup

local function createSliceHandle<T>(
    context: SessionTypes.Context,
    entry: SliceTypes.Entry,
    default: T,
    writesOf: (operationDefinition: unknown) -> ControlTypes.Writes
): PlayerDataTypes.Slice<T>
    local key = entry.key

    -- Declares an operation with its types erased for the registry (A4, A25), and answers its name.
    -- `run` and `once` are the game's own functions, checked at run time against the slice.
    local function declare(
        definition: unknown,
        name: string,
        run: unknown,
        category: string?,
        once: unknown,
        marker: unknown
    ): string
        -- Luau lets a misspelt field through a table literal: an unknown name is refused (C2).
        checkNames("operation", definition, `the operation "{tostring(name)}"`)
        if marker ~= nil then
            turnOnMarkers(context, tostring(name))
        end
        local erased: OperationTypes.Definition = {
            name = name,
            slice = key,
            writes = writesOf(definition),
            -- T, A and R are erased for the registry.
            run = run :: OperationTypes.Run,
            category = category,
            once = once :: OperationTypes.Once?,
            marker = marker :: OperationTypes.Once?,
            site = callerSite(),
        }
        return declareOperation(context.operations, context.slices, erased).name
    end

    local function operation<A, R>(
        definition: PlayerDataTypes.OperationDefinition<T, A, R>
    ): PlayerDataTypes.Operation<A, R, T>
        local name = declare(
            definition,
            definition.name,
            definition.run,
            definition.category,
            definition.once,
            definition.marker
        )
        -- Instantiated through a typed local: the old solver wants a field to match exactly.
        local sample: (args: A) -> R = carryTypes
        local dataSample: () -> T = carryData
        local handle: PlayerDataTypes.Operation<A, R, T> =
            { name = name, slice = key, sample = sample, dataSample = dataSample }
        return handle
    end

    -- An operation with no arguments (A25): its `run` is called with the data alone, and its handle
    -- takes nil, so `apply(id, action)` is complete under both solvers.
    local function action<R>(definition: PlayerDataTypes.ActionDefinition<T, R>): PlayerDataTypes.Operation<nil, R, T>
        local name = declare(
            definition,
            definition.name,
            definition.run,
            definition.category,
            definition.once,
            definition.marker
        )
        local sample: (args: nil) -> R = carryTypes
        local dataSample: () -> T = carryData
        local handle: PlayerDataTypes.Operation<nil, R, T> =
            { name = name, slice = key, sample = sample, dataSample = dataSample }
        return handle
    end

    local function updateSlice(id: Id, edit: (data: T) -> T?): Result<T>
        -- `edit` is given the value of its own slice, which is a T.
        local outcome = update(context, id, key, (edit :: unknown) :: StoreTypes.Edit)
        if outcome.ok then
            -- What `edit` returned, checked against the slice.
            return { ok = true, value = (outcome.value :: unknown) :: T }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    -- An unlocked instance holds no value (C3): it has no lease to keep a move of value behind.
    local function refuseValue(what: string)
        if context.mode == "unlocked" then
            error(`{what} of slice "{key}" declares value: an unlocked instance holds none (C3)`, 0)
        end
    end

    return {
        key = key,
        default = default,
        total = function(name: string, measure: (data: T) -> number)
            refuseValue(`the total "{tostring(name)}"`)
            -- The measure is given values of its own slice, which are T.
            local erased = (measure :: unknown) :: (data: unknown) -> number
            declareTotal(entry, name, erased, context.loads > 0)
        end,
        uniques = function(list: (data: T) -> { [string]: boolean })
            refuseValue("the uniques")
            -- The list is given values of its own slice, which are T.
            local erased = (list :: unknown) :: (data: unknown) -> { [string]: boolean }
            declareUniques(entry, erased, context.loads > 0)
        end,
        operation = operation,
        action = action,
        update = updateSlice,
        changed = function(listener: (id: Id, new: T, old: T, operation: string?, args: unknown) -> ()): Cleanup
            -- The listener is given values of its own slice, which are T.
            local erased: SessionTypes.Listener = (listener :: unknown) :: SessionTypes.Listener
            return addToList(context.listeners, key, erased)
        end,
        allow = function(hook: PlayerDataTypes.AllowHook): Cleanup
            -- `playerData.allow` filtered on this slice, as `changed` is `applied` filtered on it:
            -- the same request and answers, among the other hooks in the order they were added.
            return addAllowHook(context, function(request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
                if request.slice ~= key then
                    return nil
                end
                return hook(request)
            end)
        end,
        observe = function(watch: (id: Id, value: T) -> ()): Cleanup
            -- The watcher is given values of its own slice, which are T.
            return observeSlice(context, key, (watch :: unknown) :: (id: Id, value: unknown) -> ())
        end,
        beforeSave = function(collect: (id: Id, data: T) -> T?): Cleanup
            -- The collector is given the value of its own slice, which is a T.
            local erased: SessionTypes.Collector = (collect :: unknown) :: SessionTypes.Collector
            return addToList(context.collectors, key, erased)
        end,
    }
end

return createSliceHandle
