-- Seals the declarations of a registry (requirements S6, A15, design 30.6): the checks that need
-- every slice, run once every slice is declared, at the first load and in `checkDeclarations`.
-- Returns why the declarations cannot work together, or nil. The first call computes, keeps the
-- result in `registry.seal` and later calls return it; no slice is declared after it. `by` says
-- what sealed them, kept in `registry.sealedBy` for the error of a slice declared later (A15).
--
-- For each move, in the order the slices were declared:
--
--   `wallet step 1 reads wallet itself`
--   `wallet step 1 reads "inventry", which is not a declared slice`
--   `wallet step 1 reads inventory, a slice of another kind of record: a move stays inside one kind`
--   `wallet step 1 reads inventory after "coinsRenamd", which is not a label of inventory`
--   `wallet step 1 reads inventory after its last step "coinsRenamed": the step that drops ...`
--   `inventory step 3 drops what wallet step 1 moves, and cannot declare a way back`
--   `wallet step 1 moves into a slice that declares amounts, and declares no totals`
--
-- then the cycle of the graph of every step (`orderSteps`), and last `rollout = "twoStep"` with no
-- switches module registered: `rollout "twoStep" needs the switches module, which turns on the
-- pairs a build writes` (design 30.5). A retired source is read after its last step with the
-- label "retired" (or after one of its own labels); the removal of its data plays the part of the
-- step that drops what moved. What the caller does with a failure is its own: a raise in Studio
-- and in tests, a refusal of every load on a live server.
local KuraTypes = require("../../KuraTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local listsOf = require("./listsOf")
local orderSteps = require("./orderSteps")

-- Where a step of `key` reads `source` after, or why it cannot.
local function resolve(
    registry: SliceTypes.Registry,
    key: string,
    version: number,
    source: string,
    label: string
): (number?, string?)
    local name = `{key} step {version}`
    if source == key then
        return nil, `{name} reads {key} itself`
    end
    local lists = listsOf(registry, source)
    if lists == nil then
        return nil, `{name} reads "{source}", which is not a declared slice`
    end
    local own = listsOf(registry, key)
    local ownKind = if own ~= nil then own.kind else nil
    if lists.kind ~= ownKind then
        -- Each kind of record holds its own slices (N7): a move stays inside one kind.
        return nil, `{name} reads {source}, a slice of another kind of record: a move stays inside one kind`
    end
    local steps = lists.migrations
    local retired = registry.slices[source] == nil
    if retired and label == SliceFormat.RETIRED_LABEL then
        return #steps, nil
    end
    local after: number? = nil
    for position, step in steps do
        if step.label == label then
            after = position
        end
    end
    if after == nil then
        return nil, `{name} reads {source} after "{label}", which is not a label of {source}`
    elseif after == #steps and not retired then
        return nil,
            `{name} reads {source} after its last step "{label}": the step that drops what moved must come after it, in the same build`
    end
    local drops = steps[after + 1]
    if drops ~= nil and drops.down ~= nil then
        return nil, `{source} step {after + 1} drops what {name} moves, and cannot declare a way back`
    end
    return after, nil
end

local function sealDeclarations(registry: SliceTypes.Registry, by: string): string?
    local sealed = registry.seal
    if sealed ~= nil then
        return sealed.problem
    end
    registry.sealedBy = by
    local keys: { string } = table.clone(registry.retiredOrder or {})
    table.move(registry.order, 1, #registry.order, #keys + 1, keys)
    local reads: { [string]: { [number]: { [string]: number } } } = {}
    local renamedFrom: { [string]: { string } } = {}
    local problem: string? = nil
    for _, key in keys do
        local lists = listsOf(registry, key)
        local live = registry.slices[key]
        local steps: { KuraTypes.Migration } = if lists ~= nil then lists.migrations else {}
        for version, step in steps do
            local named = step.reads
            if named == nil or problem ~= nil then
                continue
            end
            local sources: { string } = {}
            for source in named do
                table.insert(sources, source)
            end
            table.sort(sources)
            local resolved: { [string]: number } = {}
            for _, source in sources do
                local after, refused = resolve(registry, key, version, source, named[source])
                if refused ~= nil then
                    local site = if live ~= nil then live.site else nil
                    problem = if site ~= nil then `{refused} (declared at {site})` else refused
                    break
                elseif after ~= nil then
                    resolved[source] = after
                    if live ~= nil and registry.slices[source] == nil then
                        local from = renamedFrom[key] or {}
                        table.insert(from, source)
                        renamedFrom[key] = from
                    end
                end
            end
            if problem == nil and live ~= nil and step.totals == nil then
                for _, valuable in live.valuables do
                    if valuable.kind == "amount" then
                        problem =
                            `{key} step {version} moves into a slice that declares amounts, and declares no totals`
                        break
                    end
                end
            end
            local byVersion = reads[key] or {}
            byVersion[version] = resolved
            reads[key] = byVersion
        end
    end
    local order: { SliceTypes.StepRef } = {}
    if problem == nil then
        local sorted, cycle = orderSteps(registry, reads)
        order = sorted or {}
        problem = cycle
    end
    if problem == nil and registry.rollout == "twoStep" and registry.switchOn == nil then
        problem = `rollout "twoStep" needs the switches module, which turns on the pairs a build writes`
    end
    registry.seal = { problem = problem, reported = false, order = order, reads = reads, renamedFrom = renamedFrom }
    return problem
end

return sealDeclarations
