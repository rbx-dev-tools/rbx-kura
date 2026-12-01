-- The first event of `kind` the game saw for `id`, or nil.
local StudioTypes = require("./StudioTypes")

local function findEvent(events: { StudioTypes.Event }, kind: StudioTypes.EventKind, id: number): StudioTypes.Event?
    for _, event in events do
        if event.kind == kind and event.id == id then
            return event
        end
    end
    return nil
end

return findEvent
