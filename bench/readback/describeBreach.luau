-- A breach of the read-back property in words (`runReadBack`): the seed that replays it, the
-- slice and how it was declared, where the values differ, and the changes kept before.
local ReadBackTypes = require("./ReadBackTypes")

local function describeBreach(breach: ReadBackTypes.Breach): string
    local shape = breach.shape
    local lines = {
        `seed {breach.seed}: slice {breach.slice} (reconcile {shape.reconcile}, own validator {shape.ownValidator}, migrated {shape.migrated}) reads back differently at {breach.difference}`,
    }
    for _, applied in breach.applied do
        if applied.slice == breach.slice and applied.kept then
            local change = applied.change
            local path = {}
            for _, key in change.path do
                table.insert(path, tostring(key))
            end
            table.insert(
                lines,
                `  {applied.through} {change.kind} {table.concat(path, ".")} {tostring(change.key or "")} {tostring(
                    change.value
                )}`
            )
        end
    end
    return table.concat(lines, "\n")
end

return describeBreach
