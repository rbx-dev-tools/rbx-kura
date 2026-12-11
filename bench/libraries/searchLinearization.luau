-- Looks for one order of the operations of a history, consistent with real time, in which the
-- sequential model gives every recorded answer: the search of Wing and Gong, with the memo of Lowe
-- (a pair of the set of operations already placed and the model's state is explored once), as
-- Porcupine does it. The idea came to this repository through sert (`sert.sim.linearizable`),
-- which was read, never run or copied (docs/bench.md, "Reuse of sert's simulation").
--
-- An operation may be placed next when it is not placed yet and was called before the earliest
-- return of an operation not placed yet (a call before a return at the same time): placing any
-- other would put it after a return it came after. The search places one if the model gives its
-- answer on the current state and the pair is new, and starts again from there; when none can be,
-- it undoes the last placement and tries the next candidate in its place. Every operation placed
-- (or only those of unknown outcome left) is an order; nothing left to undo means there is none.
--
-- Two things decide which order is tried first; neither changes the set of orders explored, so
-- neither changes a verdict, only how soon it comes:
--
-- * The candidates are tried by their `hint` (where the history suggests the operation applied),
--   else by their return: an answer comes right after the write that decided it, so the order of
--   the answers is most often the order the service applied them in. In the order of the calls, a
--   history where thirty operations wait together went through every early placement of each
--   before the right one (bench, `sharedBankCached`, seeds 23 and 26 of GitHub run 48810386790).
--   Lowe's just-in-time linearization places an operation no earlier than it must, the same idea.
-- * An operation whose answer leaves every state as it is (`model.observes`: a refusal, a read)
--   and fits now is placed at once, and no other is tried in its place: moving it earlier changes
--   no state and no answer, so if no order follows from placing it now, none follows from this
--   state at all. It must hold in every state, not only this one: a join of a player already
--   listed changes nothing now, but the same join after a leave lists the player, and placing it
--   early refused histories that had an order (bench, `sharedMembers`, every seed). An operation of
--   unknown outcome is never placed this way. Tried at its return instead, a refusal of five coins
--   answered after the bank had filled again sent the search back through every placement before
--   it.
--
-- An operation whose outcome is unknown (`output` nil, `ret` math.huge) takes whatever answer the
-- model gives: placed, it applied there; left once every other is placed, it never did.
local LinearizableFormat = require("./LinearizableFormat")
local LinearizableTypes = require("./LinearizableTypes")

local function searchLinearization<S, I>(
    operations: { LinearizableTypes.Operation<I> },
    model: LinearizableTypes.Model<S, I>,
    budget: number
): LinearizableTypes.Search
    local count = #operations
    -- `byReturn[rank]` is the operation of that rank by return, `tryOrder[position]` the one tried
    -- at that position, by hint then return.
    local byReturn: { number } = {}
    local tryOrder: { number } = {}
    for index, operation in operations do
        assert(operation.ret >= operation.call, `operation {operation.id} returns before its call`)
        table.insert(byReturn, index)
        table.insert(tryOrder, index)
    end
    local function earlier(key: (operation: LinearizableTypes.Operation<I>) -> number): (number, number) -> boolean
        return function(a: number, b: number): boolean
            local left, right = operations[a], operations[b]
            local first, second = key(left), key(right)
            if first ~= second then
                return first < second
            elseif left.ret ~= right.ret then
                return left.ret < right.ret
            elseif left.call ~= right.call then
                return left.call < right.call
            end
            return a < b
        end
    end
    table.sort(
        byReturn,
        earlier(function(operation: LinearizableTypes.Operation<I>): number
            return operation.ret
        end)
    )
    table.sort(
        tryOrder,
        earlier(function(operation: LinearizableTypes.Operation<I>): number
            return operation.hint or operation.ret
        end)
    )
    -- The earliest call from each position of `tryOrder` to the last: past a position where it is
    -- later than the earliest return still open, no candidate is left.
    local earliestCallFrom: { number } = {}
    earliestCallFrom[count + 1] = math.huge
    for position = count, 1, -1 do
        earliestCallFrom[position] = math.min(operations[tryOrder[position]].call, earliestCallFrom[position + 1])
    end

    local placed: { boolean } = table.create(count, false)
    local bits = buffer.create(math.max(1, math.ceil(count / 8)))
    local function flip(op: number)
        local byte = (op - 1) // 8
        buffer.writeu8(bits, byte, bit32.bxor(buffer.readu8(bits, byte), bit32.lshift(1, (op - 1) % 8)))
    end
    local seen: { [string]: boolean } = {}
    local triedOf: { [number]: { string } } = {}
    local function refused(op: number, state: S)
        local tried = triedOf[op] or {}
        triedOf[op] = tried
        local text = model.key(state)
        if #tried < LinearizableFormat.TRIED_KEPT and table.find(tried, text) == nil then
            table.insert(tried, text)
        end
    end
    -- The placements made, and for each where the search stood before it, and whether it was the
    -- only one tried there.
    local stackOp: { number } = {}
    local stackState: { S } = {}
    local stackNext: { number } = {}
    local stackHead: { number } = {}
    local stackForced: { boolean } = {}
    local state = model.init
    -- The rank of the earliest return not placed, the position of the next candidate to try, and
    -- whether the search just arrived at this state.
    local head = 1
    local nextPosition = 1
    local fresh = true
    local furthest = 0
    local steps = 0
    while true do
        while head <= count and placed[byReturn[head]] do
            head += 1
        end
        if head > count or operations[byReturn[head]].ret == math.huge then
            -- Only operations of unknown outcome are left: they never applied.
            return { phase = "linearizable", steps = steps, stuck = nil, tried = {} }
        end
        local limit = operations[byReturn[head]].ret
        local chosen: number? = nil
        local after: S = state
        local forced = false
        local dead = false
        if fresh then
            -- An operation that never changes the state and fits now goes first, alone.
            local here = model.key(state)
            local position = 1
            while position <= count and earliestCallFrom[position] <= limit do
                local op = tryOrder[position]
                position += 1
                local operation = operations[op]
                local output = operation.output
                if
                    placed[op]
                    or operation.call > limit
                    or output == nil
                    or not model.observes(operation.input, output)
                then
                    continue
                end
                steps += 1
                local reached, answer = model.step(state, operation.input)
                if answer == output then
                    flip(op)
                    local key = `{buffer.tostring(bits)}|{here}`
                    if seen[key] == nil then
                        seen[key] = true
                        chosen, after, forced = op, reached, true
                    else
                        flip(op)
                        dead = true
                    end
                    break
                end
            end
            fresh = false
        end
        local position = nextPosition
        while chosen == nil and not dead and position <= count and earliestCallFrom[position] <= limit do
            local op = tryOrder[position]
            position += 1
            local operation = operations[op]
            if placed[op] or operation.call > limit then
                continue
            end
            steps += 1
            if steps > budget then
                return { phase = "undecided", steps = steps, stuck = nil, tried = {} }
            end
            local reached, answer = model.step(state, operation.input)
            if operation.output == nil or answer == operation.output then
                flip(op)
                local key = `{buffer.tostring(bits)}|{model.key(reached)}`
                if seen[key] == nil then
                    seen[key] = true
                    chosen, after = op, reached
                else
                    flip(op)
                end
            else
                refused(op, state)
            end
        end
        if steps > budget then
            return { phase = "undecided", steps = steps, stuck = nil, tried = {} }
        end
        if chosen ~= nil then
            table.insert(stackOp, chosen)
            table.insert(stackState, state)
            table.insert(stackNext, position)
            table.insert(stackHead, head)
            table.insert(stackForced, forced)
            placed[chosen] = true
            state = after
            nextPosition = 1
            fresh = true
        else
            -- No candidate: the operation whose return is the earliest open could not be placed.
            -- Back up past the placements that were the only ones to try, to a choice left open.
            furthest = math.max(furthest, head)
            local undone = false
            while not undone do
                local depth = #stackOp
                if depth == 0 then
                    local stuck = byReturn[furthest]
                    return { phase = "violated", steps = steps, stuck = stuck, tried = triedOf[stuck] or {} }
                end
                local op = stackOp[depth]
                state = stackState[depth]
                nextPosition = stackNext[depth]
                head = stackHead[depth]
                undone = not stackForced[depth]
                stackOp[depth] = nil
                stackState[depth] = nil
                stackNext[depth] = nil
                stackHead[depth] = nil
                stackForced[depth] = nil
                placed[op] = false
                flip(op)
            end
            fresh = false
        end
    end
end

return searchLinearization
