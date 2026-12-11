-- Judges a history of operations on one object against its sequential model: whether some order of
-- the operations, consistent with real time, gives every recorded answer (`searchLinearization`).
-- When none does, it narrows the history to the few answers that already conflict
-- (`shrinkConflict`) and draws them (`drawTimeline`) with the operations that ran alongside the one
-- the search could never place, and the states it was refused in.
--
-- The model must be deterministic; an operation of unknown outcome is placed anywhere after its
-- call, or never. Histories of several objects are judged one object at a time: an order exists
-- for the whole exactly when it exists for each object (linearizability is local).
local LinearizableFormat = require("./LinearizableFormat")
local LinearizableTypes = require("./LinearizableTypes")
local drawTimeline = require("./drawTimeline")
local searchLinearization = require("./searchLinearization")
local shrinkConflict = require("./shrinkConflict")

local function checkLinearizable<S, I>(
    operations: { LinearizableTypes.Operation<I> },
    model: LinearizableTypes.Model<S, I>
): LinearizableTypes.Verdict
    local search = searchLinearization(operations, model, LinearizableFormat.SEARCH_STEPS)
    local stuck = search.stuck
    if search.phase ~= "violated" or stuck == nil then
        return { phase = search.phase, steps = search.steps, stuck = nil, tried = {}, conflict = {}, timeline = "" }
    end
    local blocked = operations[stuck]
    local id = blocked.id
    local kept, counts = shrinkConflict(operations, model, id)

    -- The narrowed history, to find the states the answer was refused in: those of the whole
    -- history are more, and some of them belong to orders the other answers rule out.
    local narrowed: { LinearizableTypes.Operation<I> } = {}
    local conflict: { LinearizableTypes.Operation<I> } = {}
    local shown: { LinearizableTypes.Operation<I> } = {}
    local counted: { [string]: boolean } = {}
    for index, operation in kept do
        if counts[index] then
            table.insert(narrowed, operation)
            table.insert(conflict, operation)
            table.insert(shown, operation)
            counted[operation.id] = true
        else
            local loose = table.clone(operation)
            loose.output = nil
            table.insert(narrowed, loose)
        end
    end
    local again = searchLinearization(narrowed, model, LinearizableFormat.SHRINK_SEARCH_STEPS)
    local tried = if again.phase == "violated"
            and again.stuck ~= nil
            and narrowed[again.stuck].id == id
        then again.tried
        else search.tried

    -- With them, the operations whose time overlaps that of the blocked one, nearest first.
    local alongside: { LinearizableTypes.Operation<I> } = {}
    for _, operation in kept do
        if not counted[operation.id] and operation.call < blocked.ret and operation.ret > blocked.call then
            table.insert(alongside, operation)
        end
    end
    table.sort(alongside, function(a: LinearizableTypes.Operation<I>, b: LinearizableTypes.Operation<I>): boolean
        return math.abs(a.call - blocked.call) < math.abs(b.call - blocked.call)
    end)
    for index = 1, math.min(#alongside, LinearizableFormat.TIMELINE_ALONGSIDE) do
        table.insert(shown, alongside[index])
    end

    table.sort(conflict, function(a: LinearizableTypes.Operation<I>, b: LinearizableTypes.Operation<I>): boolean
        return a.call < b.call
    end)
    local ids: { string } = {}
    for _, operation in conflict do
        table.insert(ids, operation.id)
    end
    return {
        phase = "violated",
        steps = search.steps,
        stuck = id,
        tried = tried,
        conflict = ids,
        timeline = drawTimeline(shown, id, tried, counted),
    }
end

return checkLinearizable
