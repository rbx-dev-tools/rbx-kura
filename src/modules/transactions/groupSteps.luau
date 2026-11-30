-- Sorts the steps of a transaction by the record they change: the participants, in the order of
-- their names (the order every server takes them in), and the steps of each, in the order given.
local TransactionTypes = require("./TransactionTypes")

export type Grouped = {
    participants: { string },
    steps: { [string]: { TransactionTypes.NamedStep } },
}

local function groupSteps(recordOf: (id: TransactionTypes.Id) -> string, steps: { TransactionTypes.Step }): Grouped
    local participants: { string } = {}
    local byRecord: { [string]: { TransactionTypes.NamedStep } } = {}
    for _, step in steps do
        local record = recordOf(step.id)
        local list = byRecord[record]
        if list == nil then
            list = {}
            byRecord[record] = list
            table.insert(participants, record)
        end
        table.insert(list, { operation = step.operation.name, args = step.args })
    end
    table.sort(participants)
    return { participants = participants, steps = byRecord }
end

return groupSteps
