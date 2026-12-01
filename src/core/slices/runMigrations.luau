-- Runs, on a value of a slice, the migrations of that slice a record does not list yet, in the
-- order they were declared (requirement S2). The caller gives a copy: a migration may change what
-- it is given. Each runs through the yield check (A12). Returns the migrated value and the names it
-- ran, then why the chain stopped, if it did, and whether it stopped on a yield.
--
-- A step that declares a validator has its output checked before the next step runs (S5), so a
-- step that produces a wrong shape is named, not the one that later chokes on it. The steps before
-- it that declare none are named too: the first validator that refuses checks their work as well.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function runMigrations(
    entry: SliceTypes.Entry,
    value: unknown,
    listed: { [string]: boolean },
    detectYields: boolean
): (unknown, { string }, string?, boolean)
    local ran: { string } = {}
    local unchecked: { string } = {}
    local current = value
    for _, migration in entry.migrations do
        local name = entry.key .. SliceFormat.MIGRATION_SEPARATOR .. migration.name
        if not listed[name] then
            local failure, migrated = callGame(detectYields, migration.up, current)
            if failure ~= nil then
                return nil, ran, `{name}: {failure.traceback}`, failure.kind == "Yielded"
            end
            current = migrated
            table.insert(ran, name)
            local validate = migration.validate
            if validate == nil then
                table.insert(unchecked, migration.name)
            else
                local refused, passed = callGame(detectYields, validate, current)
                if refused ~= nil or passed ~= true then
                    local before = if #unchecked > 0
                        then ` (it also checks the steps before it with no validator: {table.concat(unchecked, ", ")})`
                        else ""
                    local raised = if refused ~= nil
                        then `: its validator {failureVerb(refused.kind)} {refused.traceback}`
                        else ""
                    return nil,
                        ran,
                        `{name}: slice "{entry.key}", step "{migration.name}" produced a value its validator refuses{before}{raised}`,
                        refused ~= nil and refused.kind == "Yielded"
                end
                table.clear(unchecked)
            end
        end
    end
    return current, ran, nil, false
end

return runMigrations
