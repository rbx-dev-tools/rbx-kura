-- What a `Pending` said against what the keys hold (requirement A6): a transfer reported as done
-- is in its target's record, applied, parked or waiting in the inbox. One reported done that the
-- target does not have is the worst lie the module could tell.
local TransferTypes = require("./TransferTypes")
local entryKey = require("../../src/modules/inbox/entryKey")

local function checkPendings(
    started: { TransferTypes.Pending },
    stored: { TransferTypes.Stored },
    violations: { TransferTypes.Violation }
)
    local byName: { [string]: TransferTypes.Stored } = {}
    for _, one in stored do
        byName[one.name] = one
    end
    for _, pending in started do
        local source, target, text = string.match(pending.id, "^(.-)>(.-)#(%d+)$")
        local seq = tonumber(text)
        if pending.status() == "done" and source ~= nil and target ~= nil and seq ~= nil then
            local record = byName[target]
            local there = record ~= nil
                and (
                    (record.applied[source] or record.appliedFloor) >= seq
                    or record.inbox[entryKey(source, seq)] ~= nil
                )
            if not there then
                table.insert(violations, {
                    id = "A6",
                    rule = "a transfer reported as done is not in its target's record",
                    detail = pending.id,
                })
            end
        end
    end
end

return checkPendings
