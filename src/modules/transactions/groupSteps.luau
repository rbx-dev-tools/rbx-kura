-- Sorts the steps of a transaction by the record they change: the participants, in the order of
-- their names (the order every server takes them in), and the steps of each, in the order given.
local KuraTypes = require("../../KuraTypes")
local TransactionTypes = require("./TransactionTypes")

local function groupSteps(
    recordOf: (id: KuraTypes.Id) -> string,
    steps: { KuraTypes.OperationStep }
): TransactionTypes.Grouped
    local participants: { string } = {}
    local byRecord: { [string]: { KuraTypes.NamedStep } } = {}
    for _, step in steps do
        local record = recordOf(step.id)
        local list = byRecord[record]
        if list == nil then
            list = {}
            byRecord[record] = list
            table.insert(participants, record)
        end
        table.insert(list, { operation = step.operation, args = step.args })
    end
    table.sort(participants)
    return { participants = participants, steps = byRecord }
end

return groupSteps
