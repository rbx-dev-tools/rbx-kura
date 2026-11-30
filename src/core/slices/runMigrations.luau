-- Runs, on a value of a slice, the migrations of that slice a record does not list yet, in the
-- order they were declared (requirement S2). The caller gives a copy: a migration may change what
-- it is given. Returns the migrated value and the names it ran, then why the chain stopped, if it
-- did.
--
-- A step that declares a validator has its output checked before the next step runs (S5), so a
-- step that produces a wrong shape is named, not the one that later chokes on it. The steps before
-- it that declare none are named too: the first validator that refuses checks their work as well.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local traceProblem = require("../../libraries/traceProblem")

local function runMigrations(
    entry: SliceTypes.Entry,
    value: unknown,
    listed: { [string]: boolean }
): (unknown, { string }, string?)
    local ran: { string } = {}
    local unchecked: { string } = {}
    local current = value
    for _, migration in entry.migrations do
        local name = entry.key .. SliceFormat.MIGRATION_SEPARATOR .. migration.name
        if not listed[name] then
            local ok, result = xpcall(migration.up, traceProblem, current)
            if not ok then
                return nil, ran, `{name}: {tostring(result)}`
            end
            current = result
            table.insert(ran, name)
            local validate = migration.validate
            if validate == nil then
                table.insert(unchecked, migration.name)
            else
                local checked, valid = xpcall(validate, traceProblem, current)
                if not checked or valid ~= true then
                    local before = if #unchecked > 0
                        then ` (it also checks the steps before it with no validator: {table.concat(unchecked, ", ")})`
                        else ""
                    local raised = if checked then "" else `: its validator raised {tostring(valid)}`
                    return nil,
                        ran,
                        `{name}: slice "{entry.key}", step "{migration.name}" produced a value its validator refuses{before}{raised}`
                end
                table.clear(unchecked)
            end
        end
    end
    return current, ran, nil
end

return runMigrations
