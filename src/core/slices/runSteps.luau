-- Runs the steps of one load (requirements S2, S5, S6, design 30.3 step 4 and 30.4): every step of
-- every slice above the version it stands at in `walk`, in the sealed order (`orderSteps`), on the
-- copies `walk` holds; a slice `walk` gives no position to, of another kind of record, is skipped.
-- Each runs through the yield check (A12). Returns why the walk stopped, if it did, and whether it
-- stopped on a yield; `walk` then holds what ran before.
--
-- A plain step gets its slice's value. A move gets it and a copy of each source as it stands after
-- the labelled step: a source the record held past that step is a move added after its source
-- dropped what it reads, refused (30.4). A source the record did not hold is given as it stands,
-- nil unless a move of its own gave it a value.
--
-- A step that declares a validator has its output checked before the next step of its slice runs
-- (S5), naming the steps before it with none. A move that declares totals is measured before it
-- runs, then once it ran and the step after each label it reads ran too (a retired source read
-- after its last step counts as nil): a total that changes refuses, unless it went down and the
-- move names it in `loses` (S6).
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local deepCopy = require("../../libraries/deepCopy")
local failureVerb = require("../../libraries/failureVerb")
local listsOf = require("./listsOf")
local measureMove = require("./measureMove")
local stepName = require("./stepName")

-- A move whose totals wait for the steps that drop what moved.
type Pending = {
    name: string,
    step: PlayerDataTypes.Migration,
    before: { [string]: number },
    after: { [string]: unknown },
    -- The step each source still waits for, by source.
    waiting: { [string]: number },
}

-- Why the totals of a move changed, or nil.
local function compare(pending: Pending, after: { [string]: number }): string?
    local loses = pending.step.loses or {}
    local names: { string } = {}
    for total in pending.before do
        table.insert(names, total)
    end
    table.sort(names)
    for _, total in names do
        local was, now = pending.before[total], after[total]
        if now ~= was and not (now < was and loses[total]) then
            local why = if now < was then ", and the move does not name it in loses" else ""
            return `{pending.name}: the total "{total}" was {was} before the move and is {now} after it{why}`
        end
    end
    return nil
end

local function runSteps(
    registry: SliceTypes.Registry,
    seal: SliceTypes.Seal,
    walk: SliceTypes.Walk,
    detectYields: boolean
): (string?, boolean)
    local values, positions = walk.values, walk.positions
    local unchecked: { [string]: { string } } = {}
    local pendings: { Pending } = {}

    -- Measures the moves whose last awaited step this was.
    local function settle(key: string, version: number): (string?, boolean)
        for index = #pendings, 1, -1 do
            local pending = pendings[index]
            if pending.waiting[key] == version then
                pending.after[key] = deepCopy(values[key])
                pending.waiting[key] = nil
            end
            if next(pending.waiting) == nil then
                table.remove(pendings, index)
                local after, problem, yielded = measureMove(pending.name, pending.step, pending.after, detectYields)
                if after == nil then
                    return problem, yielded
                end
                local changed = compare(pending, after)
                if changed ~= nil then
                    return changed, false
                end
            end
        end
        return nil, false
    end

    for _, ref in seal.order do
        local key, version = ref.key, ref.version
        local standing = positions[key]
        if standing == nil or version <= standing then
            -- A slice of another kind of record than this load's (N7) has no position: skipped.
            continue
        end
        local lists = listsOf(registry, key)
        local step = if lists ~= nil then lists.migrations[version] else nil
        if step == nil then
            continue
        end
        local name = stepName(key, version, step.label)
        local failure: LibraryTypes.Failure? = nil
        local output: unknown = nil
        local move, up = step.move, step.up
        if move ~= nil then
            local reads: { [string]: number } = seal.reads[key][version] or {}
            local sources: { [string]: unknown } = {}
            local pending: Pending? = nil
            if step.totals ~= nil then
                local created: Pending = { name = name, step = step, before = {}, after = {}, waiting = {} }
                pending = created
            end
            for source, after in reads do
                local at = positions[source]
                if walk.held[source] and at > after then
                    return `the move {name} reads {source} after step {after}, and the record holds {source} at step {at}: the move was added after {source} dropped what it reads`,
                        false
                end
                sources[source] = deepCopy(values[source])
                if pending ~= nil then
                    local sourceLists = listsOf(registry, source)
                    if at == after and sourceLists ~= nil and sourceLists.migrations[after + 1] ~= nil then
                        pending.waiting[source] = after + 1
                    elseif at == after and registry.slices[source] == nil then
                        -- A retired source read after its last step: its data leaves the key.
                        pending.after[source] = nil
                    else
                        pending.after[source] = deepCopy(values[source])
                    end
                end
            end
            if pending ~= nil then
                local slices = table.clone(sources)
                slices[key] = deepCopy(values[key])
                local before, problem, yielded = measureMove(name, step, slices, detectYields)
                if before == nil then
                    return problem, yielded
                end
                pending.before = before
                table.insert(pendings, pending)
            end
            failure, output = callGame(detectYields, move, values[key], sources)
        elseif up ~= nil then
            failure, output = callGame(detectYields, up, values[key])
        end
        if failure ~= nil then
            return `{name}: {failure.traceback}`, failure.kind == "Yielded"
        end
        values[key] = output
        positions[key] = version
        walk.ran[key] = (walk.ran[key] or 0) + 1
        local validate = step.validate
        local before = unchecked[key] or {}
        unchecked[key] = before
        if validate == nil then
            table.insert(before, `step {version}`)
        else
            local refused, passed = callGame(detectYields, validate, output)
            if refused ~= nil or passed ~= true then
                local earlier = if #before > 0
                    then ` (it also checks the steps before it with no validator: {table.concat(before, ", ")})`
                    else ""
                local raised = if refused ~= nil
                    then `: its validator {failureVerb(refused.kind)} {refused.traceback}`
                    else ""
                return `{name} produced a value its validator refuses{earlier}{raised}`,
                    refused ~= nil and refused.kind == "Yielded"
            end
            table.clear(before)
        end
        for _, pending in pendings do
            if pending.step == step then
                -- This slice at the move's version: the "after" of the slice that received.
                pending.after[key] = deepCopy(output)
            end
        end
        local problem, yielded = settle(key, version)
        if problem ~= nil then
            return problem, yielded
        end
    end
    -- A move whose source never reached the step after its label (it cannot, by the order): the
    -- slices as they stand.
    for _, pending in pendings do
        for source in pending.waiting do
            pending.after[source] = deepCopy(values[source])
        end
        table.clear(pending.waiting)
    end
    return settle("", 0)
end

return runSteps
