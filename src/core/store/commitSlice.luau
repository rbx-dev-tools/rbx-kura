-- Keeps a new value of a slice in a session's memory and tells the listeners of `changed`
-- (requirement A5): the one change of a plain update. Steps keep all their slices before anyone
-- is told (`applySteps`).
local SessionTypes = require("../session/SessionTypes")
local keepSlice = require("./keepSlice")
local tellChanged = require("./tellChanged")

local function commitSlice(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    old: unknown,
    operation: string?
)
    keepSlice(context, session, key, new)
    tellChanged(context, session, key, new, old, operation, nil)
end

return commitSlice
