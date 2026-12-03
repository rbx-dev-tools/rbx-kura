-- Routes the steps of a transaction to the instances of the group that hold their records (design
-- 36.3), and sorts them by participant. Never yields. Returns the routed steps, or nil with the
-- reason and the detail of the refusal: nothing is written either way.
--
-- A step goes to the instance that declares its operation. Operation names are unique in a game,
-- so that is one instance; when several instances declare the name, only those that hold the
-- step's record are kept, and exactly one must remain: two that both declare the operation and
-- both hold the record are truly ambiguous ("Ambiguous"). No kind of record is assumed. A group
-- of one instance routes every step to it, as before groups existed.
--
-- A participant is named by its record name on the first instance, and by "<storeName>:<record>"
-- on any other (`Member.prefix`), so two records of the same name in two stores are two
-- participants, and a trade on the first instance alone is named as it always was.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")

local function routeSteps(
    state: TransactionTypes.State,
    steps: { Kura.OperationStep }
): (TransactionTypes.Routed?, Kura.Reason?, unknown?)
    local members = state.members
    local routed: TransactionTypes.Routed = { participants = {}, steps = {}, places = {} }
    for _, step in steps do
        local chosen: TransactionTypes.Member? = nil
        if #members == 1 then
            chosen = members[1]
        else
            local declaring: { TransactionTypes.Member } = {}
            for _, member in members do
                if member.host.declares(step.operation) then
                    table.insert(declaring, member)
                end
            end
            if #declaring == 0 then
                return nil, "UnknownOperation", step.operation
            elseif #declaring == 1 then
                chosen = declaring[1]
            else
                local holding: { TransactionTypes.Member } = {}
                for _, member in declaring do
                    local host = member.host
                    if host.checkTarget(step.id) == nil and host.sessionOf(host.recordOf(step.id)) ~= nil then
                        table.insert(holding, member)
                    end
                end
                if #holding > 1 then
                    return nil, "Invalid", "Ambiguous"
                end
                -- None holds it: the first that declares it names the record the refusal reports.
                chosen = holding[1] or declaring[1]
            end
        end
        assert(chosen ~= nil, "a step is routed to an instance")
        local record = chosen.host.recordOf(step.id)
        local name = chosen.prefix .. record
        local list = routed.steps[name]
        if list == nil then
            list = {}
            routed.steps[name] = list
            routed.places[name] = { member = chosen, record = record }
            table.insert(routed.participants, name)
        end
        table.insert(list, { operation = step.operation, args = step.args })
    end
    table.sort(routed.participants)
    return routed, nil, nil
end

return routeSteps
