-- The one order in which a load runs the steps of every slice (requirement S6, design 30.4): a
-- topological order of the graph whose nodes are the steps (s, i) of every slice, live and
-- retired, and whose edges are
--
--   (s, i - 1) before (s, i)             within a slice;
--   (s, p) before (t, k)                 a move (t, k) reads s after its step p;
--   (t, k) before (s, p + 1)             the step that drops what moved runs after the move.
--
-- Ties are broken by the order the slices were declared (the retired ones first, then the live
-- ones), then by step, so the same declarations always give the same order. A load runs the part
-- of this order above the stored versions: the graph of one load is a part of this one, so a load
-- never meets a cycle the declarations did not.
--
-- `reads` holds the resolved moves (`sealDeclarations`): by slice, by version, the step of each
-- source the move reads after. Returns the order, or nil and the message that walks a cycle once.
local SliceTypes = require("./SliceTypes")
local listsOf = require("./listsOf")

-- How a message names a step of a slice: `step 1 ("opened")`.
local function words(registry: SliceTypes.Registry, key: string, version: number): string
    local lists = listsOf(registry, key)
    local step = if lists ~= nil then lists.migrations[version] else nil
    local label = if step ~= nil then step.label else nil
    return if label ~= nil then `step {version} ("{label}")` else `step {version}`
end

local function orderSteps(
    registry: SliceTypes.Registry,
    reads: { [string]: { [number]: { [string]: number } } }
): ({ SliceTypes.StepRef }?, string?)
    local keys: { string } = table.clone(registry.retiredOrder or {})
    table.move(registry.order, 1, #registry.order, #keys + 1, keys)
    local nodes: { [string]: { SliceTypes.OrderNode } } = {}
    local all: { SliceTypes.OrderNode } = {}
    for rank, key in keys do
        local lists = listsOf(registry, key)
        local chain: { SliceTypes.OrderNode } = {}
        for version = 1, if lists ~= nil then #lists.migrations else 0 do
            local node: SliceTypes.OrderNode =
                { key = key, version = version, rank = rank, waiting = 0, after = {}, before = {}, placed = false }
            table.insert(chain, node)
            table.insert(all, node)
        end
        nodes[key] = chain
    end
    local function link(from: SliceTypes.OrderNode?, to: SliceTypes.OrderNode?)
        if from ~= nil and to ~= nil and table.find(from.after, to) == nil then
            table.insert(from.after, to)
            table.insert(to.before, from)
            to.waiting += 1
        end
    end
    for _, chain in nodes do
        for version = 2, #chain do
            link(chain[version - 1], chain[version])
        end
    end
    for key, moves in reads do
        for version, sources in moves do
            local move = nodes[key][version]
            for source, after in sources do
                local chain = nodes[source] or {}
                link(chain[after], move)
                link(move, chain[after + 1])
            end
        end
    end

    local order: { SliceTypes.StepRef } = {}
    while #order < #all do
        local best: SliceTypes.OrderNode? = nil
        for _, node in all do
            if not node.placed and node.waiting == 0 and (best == nil or node.rank < best.rank) then
                best = node
            end
        end
        if best == nil then
            break
        end
        best.placed = true
        table.insert(order, { key = best.key, version = best.version })
        for _, next in best.after do
            next.waiting -= 1
        end
    end
    if #order == #all then
        return order, nil
    end

    -- A cycle: walk back from a step left out, through steps left out, until one repeats.
    local walked: { SliceTypes.OrderNode } = {}
    local current: SliceTypes.OrderNode? = nil
    for _, node in all do
        if not node.placed then
            current = node
            break
        end
    end
    while current ~= nil and table.find(walked, current) == nil do
        table.insert(walked, current)
        local previous: SliceTypes.OrderNode? = nil
        for _, before in current.before do
            if not before.placed then
                previous = before
                break
            end
        end
        current = previous
    end
    local cycle: { SliceTypes.OrderNode } = {}
    if current ~= nil then
        for index = table.find(walked, current) or 1, #walked do
            table.insert(cycle, walked[index])
        end
    end
    -- The moves on the cycle, once each, in the order their slices were declared.
    local moves: { SliceTypes.OrderNode } = {}
    for _, node in cycle do
        local sources = if reads[node.key] ~= nil then reads[node.key][node.version] else nil
        if sources ~= nil and table.find(moves, node) == nil then
            table.insert(moves, node)
        end
    end
    table.sort(moves, function(a: SliceTypes.OrderNode, b: SliceTypes.OrderNode): boolean
        return if a.rank ~= b.rank then a.rank < b.rank else a.version < b.version
    end)
    local parts: { string } = {}
    for _, move in moves do
        for source, after in reads[move.key][move.version] do
            local onCycle = false
            for _, node in cycle do
                onCycle = onCycle or node.key == source
            end
            if onCycle then
                table.insert(
                    parts,
                    `{move.key} {words(registry, move.key, move.version)} reads {source} after {words(
                        registry,
                        source,
                        after
                    )}`
                )
            end
        end
    end
    return nil,
        `the moves between slices form a cycle: {table.concat(parts, ", and ")}. Move one of them to a later step.`
end

return orderSteps
