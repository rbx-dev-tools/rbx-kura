-- No two owners: at no instant do two servers both let value out of the same record.
--
-- Each server says when value started and stopped being able to move (the `canMoveValueChanged`
-- signal of the core), on its own wall clock. Two servers whose spans of moving value overlap by
-- more than their clocks may disagree fail the scenario; an overlap within that tolerance cannot be
-- decided and leaves a doubt. The smallest gap between two servers is kept as a measure. A span
-- never ended runs to the end of time: a server where value never stopped moving overlaps whoever
-- came next.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local pickEvents = require("./pickEvents")

type Span = { role: string, from: number, to: number }

local function checkOwners(events: { CoreRunTypes.Event }, scenario: string, findings: CoreRunTypes.Findings)
    for _, record in { "player", "world" } do
        local spans: { Span } = {}
        local open: { [string]: Span } = {}
        local changes = pickEvents(events, scenario, nil, "signal.canMoveValueChanged", record)
        for _, change in changes do
            local span = open[change.role]
            if change.fields.value == "open" and span == nil then
                local started: Span = { role = change.role, from = change.at, to = math.huge }
                open[change.role] = started
                table.insert(spans, started)
            elseif change.fields.value == "closed" and span ~= nil then
                span.to = change.at
                open[change.role] = nil
            end
        end

        local smallest: number? = nil
        for first = 1, #spans do
            for second = first + 1, #spans do
                local a, b = spans[first], spans[second]
                if a.role == b.role then
                    continue
                end
                -- Positive when the two spans are apart, negative by how long they overlap.
                local gap = math.max(a.from, b.from) - math.min(a.to, b.to)
                if smallest == nil or gap < smallest then
                    smallest = gap
                end
                if gap < -CoreRunFormat.CLOCK_TOLERANCE_MS then
                    findings.fail(
                        `two owners: {a.role} and {b.role} could both move value on the {record} record`
                            .. ` for {string.format("%.0f", -gap)} ms`
                    )
                elseif gap < 0 then
                    findings.doubt(
                        `{a.role} and {b.role} read as both able to move value for {string.format("%.0f", -gap)} ms`
                            .. ` on the {record} record, less than two wall clocks may disagree`
                    )
                end
            end
        end
        if smallest ~= nil and smallest ~= math.huge and smallest ~= -math.huge then
            findings.measure(`{record}OwnerGapMs`, smallest)
        end
    end
end

return checkOwners
