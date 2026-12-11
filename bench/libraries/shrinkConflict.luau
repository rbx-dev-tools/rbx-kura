-- Narrows a history that admits no order to the few answers that already conflict, failing at the
-- same operation (`stuck`). Two cuts, each of which can only widen the set of orders, so what still
-- fails after them failed before (the narrowing never invents a conflict):
--
-- 1. The operations called after the return of `stuck` go: no order places them before it.
-- 2. The answers of the others are let go, by chunks, halves down to single operations: an
--    operation let go still ran between its call and its return, but its answer is whatever the
--    model gives there. A chunk stays let go when the history still fails at `stuck`.
--
-- Returns, by index into `operations`, the operations kept (after cut 1) and whether each answer
-- still counts: those that do, with `stuck`, admit no order by themselves. It is the smallest set
-- this greedy pass finds, not always the smallest there is. Each search is bounded, and so is the
-- whole pass: a search that gives up counts as passing, which keeps an answer, never drops one
-- wrongly.
local LinearizableFormat = require("./LinearizableFormat")
local LinearizableTypes = require("./LinearizableTypes")
local searchLinearization = require("./searchLinearization")

local function shrinkConflict<S, I>(
    operations: { LinearizableTypes.Operation<I> },
    model: LinearizableTypes.Model<S, I>,
    stuck: string
): ({ LinearizableTypes.Operation<I> }, { boolean })
    local spent = 0
    local function stillFails(candidate: { LinearizableTypes.Operation<I> }): boolean
        if spent >= LinearizableFormat.SHRINK_STEPS then
            return false
        end
        local search = searchLinearization(candidate, model, LinearizableFormat.SHRINK_SEARCH_STEPS)
        spent += search.steps
        return search.phase == "violated" and search.stuck ~= nil and candidate[search.stuck].id == stuck
    end

    local kept = operations
    local blocked: LinearizableTypes.Operation<I>? = nil
    for _, operation in operations do
        if operation.id == stuck then
            blocked = operation
        end
    end
    if blocked ~= nil then
        local before: { LinearizableTypes.Operation<I> } = {}
        for _, operation in operations do
            if operation.call < blocked.ret then
                table.insert(before, operation)
            end
        end
        if #before < #kept and stillFails(before) then
            kept = before
        end
    end

    -- The answers that may be let go: known, and not that of `stuck`.
    local counts: { boolean } = {}
    local free: { number } = {}
    for index, operation in kept do
        counts[index] = operation.output ~= nil
        if operation.output ~= nil and operation.id ~= stuck then
            table.insert(free, index)
        end
    end
    local function withAnswers(): { LinearizableTypes.Operation<I> }
        local candidate: { LinearizableTypes.Operation<I> } = {}
        for index, operation in kept do
            if counts[index] or operation.output == nil then
                table.insert(candidate, operation)
            else
                local loose = table.clone(operation)
                loose.output = nil
                table.insert(candidate, loose)
            end
        end
        return candidate
    end

    local size = math.max(1, #free // 2)
    while #free > 0 do
        local start = 1
        while start <= #free do
            local chunk: { number } = {}
            for position = start, math.min(#free, start + size - 1) do
                table.insert(chunk, free[position])
            end
            for _, index in chunk do
                counts[index] = false
            end
            if stillFails(withAnswers()) then
                for _ = 1, #chunk do
                    table.remove(free, start)
                end
            else
                for _, index in chunk do
                    counts[index] = true
                end
                start += size
            end
        end
        if size == 1 then
            break
        end
        size = math.max(1, size // 2)
    end
    return kept, counts
end

return shrinkConflict
