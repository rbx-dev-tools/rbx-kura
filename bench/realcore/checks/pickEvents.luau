-- The events of one scenario with a given name, of one role when one is given and about one
-- record ("player" or "world") when one is given, in the order they were sent by their server.
local CoreRunTypes = require("../CoreRunTypes")

local function pickEvents(
    events: { CoreRunTypes.Event },
    scenario: string,
    role: string?,
    name: string,
    record: string?
): { CoreRunTypes.Event }
    local picked: { CoreRunTypes.Event } = {}
    for _, event in events do
        if
            event.scenario == scenario
            and event.name == name
            and (role == nil or event.role == role)
            and (record == nil or event.fields.record == record)
        then
            table.insert(picked, event)
        end
    end
    table.sort(picked, function(a: CoreRunTypes.Event, b: CoreRunTypes.Event): boolean
        if a.role ~= b.role then
            return a.role < b.role
        end
        return a.n < b.n
    end)
    return picked
end

return pickEvents
