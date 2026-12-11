-- Looks for one order of the operations of a history, consistent with real time, in which the
-- sequential model gives every recorded answer: the search of Wing and Gong, with the memo of Lowe
-- (a pair of the set of operations already placed and the model's state is explored once), as
-- Porcupine does it. The idea came to this repository through sert (`sert.sim.linearizable`),
-- which was read, never run or copied (docs/bench.md, "Reuse of sert's simulation").
--
-- The calls and returns are one list sorted by time, a call before a return at the same time. The
-- search walks it: at a call, it places that operation next if the model gives its answer on the
-- current state (and the pair is new), takes it out of the list with its return, and starts again
-- from the head; else it tries the next entry. At a return whose operation is not placed, the
-- last placement is undone and the search goes on after it. The list emptied is an order; a return
-- reached with nothing left to undo means there is none.
--
-- An operation whose outcome is unknown (`output` nil, `ret` math.huge) takes whatever answer the
-- model gives: placed, it applied there; left until after every other, it never did.
local LinearizableFormat = require("./LinearizableFormat")
local LinearizableTypes = require("./LinearizableTypes")

-- A call or a return of the operation numbered `op`, at time `t`.
type Entry = { op: number, call: boolean, t: number }

local function searchLinearization<S, I>(
    operations: { LinearizableTypes.Operation<I> },
    model: LinearizableTypes.Model<S, I>,
    budget: number
): LinearizableTypes.Search
    local count = #operations
    -- Entry `position` (1 to 2 * count) is the call or the return of `opOf[position]`; 0 is the
    -- head of the list and `tail` its end.
    local entries: { Entry } = {}
    for index, operation in operations do
        assert(operation.ret >= operation.call, `operation {operation.id} returns before its call`)
        table.insert(entries, { op = index, call = true, t = operation.call })
        table.insert(entries, { op = index, call = false, t = operation.ret })
    end
    table.sort(entries, function(a: Entry, b: Entry): boolean
        if a.t ~= b.t then
            return a.t < b.t
        elseif a.call ~= b.call then
            return a.call
        end
        return a.op < b.op
    end)
    local tail = #entries + 1
    local opOf: { number } = {}
    local isCall: { boolean } = {}
    local returnOf: { number } = {}
    local nextOf: { [number]: number } = {}
    local prevOf: { [number]: number } = {}
    for position, entry in entries do
        opOf[position] = entry.op
        isCall[position] = entry.call
        if not entry.call then
            returnOf[entry.op] = position
        end
    end
    for position = 0, tail do
        nextOf[position] = position + 1
        prevOf[position] = position - 1
    end
    local function unlink(position: number)
        nextOf[prevOf[position]] = nextOf[position]
        prevOf[nextOf[position]] = prevOf[position]
    end
    local function relink(position: number)
        nextOf[prevOf[position]] = position
        prevOf[nextOf[position]] = position
    end

    local bits = buffer.create(math.max(1, math.ceil(count / 8)))
    local function flip(op: number)
        local byte = (op - 1) // 8
        buffer.writeu8(bits, byte, bit32.bxor(buffer.readu8(bits, byte), bit32.lshift(1, (op - 1) % 8)))
    end
    local seen: { [string]: boolean } = {}
    local triedOf: { [number]: { string } } = {}
    local stackAt: { number } = {}
    local stackState: { S } = {}
    local state = model.init
    local entry = nextOf[0]
    local furthest = 0
    local steps = 0
    while nextOf[0] ~= tail do
        steps += 1
        if steps > budget then
            return { phase = "undecided", steps = steps, stuck = nil, tried = {} }
        end
        local op = opOf[entry]
        if isCall[entry] then
            local operation = operations[op]
            local after, answer = model.step(state, operation.input)
            local placed = false
            if operation.output == nil or answer == operation.output then
                flip(op)
                local key = `{buffer.tostring(bits)}|{model.key(after)}`
                if seen[key] == nil then
                    seen[key] = true
                    table.insert(stackAt, entry)
                    table.insert(stackState, state)
                    state = after
                    unlink(entry)
                    unlink(returnOf[op])
                    entry = nextOf[0]
                    placed = true
                else
                    flip(op)
                end
            else
                local tried = triedOf[op] or {}
                triedOf[op] = tried
                local text = model.key(state)
                if #tried < LinearizableFormat.TRIED_KEPT and table.find(tried, text) == nil then
                    table.insert(tried, text)
                end
            end
            if not placed then
                entry = nextOf[entry]
            end
        else
            furthest = math.max(furthest, entry)
            local depth = #stackAt
            if depth == 0 then
                local stuck = opOf[furthest]
                return { phase = "violated", steps = steps, stuck = stuck, tried = triedOf[stuck] or {} }
            end
            local undone = stackAt[depth]
            state = stackState[depth]
            stackAt[depth] = nil
            stackState[depth] = nil
            flip(opOf[undone])
            relink(returnOf[opOf[undone]])
            relink(undone)
            entry = nextOf[undone]
        end
    end
    return { phase = "linearizable", steps = steps, stuck = nil, tried = {} }
end

return searchLinearization
