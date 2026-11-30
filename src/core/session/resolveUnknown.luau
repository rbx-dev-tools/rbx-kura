-- Settles the saves whose outcome was unknown, from what a later transform saw in the key (design
-- 8.2, requirement E1). The record keeps `lastSession = { session, revision }`:
--
--   the key holds exactly revision r of this session            r was saved
--   it holds a later revision of this session                   r stays unknown, for good: a later
--                                                               write replaced it, and whether r
--                                                               had landed before can no longer be
--                                                               told. Nothing is claimed.
--   it holds a lower one, and this new write committed          r failed: the key changed under
--                                                               it, and the revision check
--                                                               cancels it if it still arrives
--   anything else                                               r waits for the next write
--
-- "Saved" means that very state was in the key, never "something newer was": a save declared
-- saved is a write of exactly that data. The first row holds even when the value seen came from
-- the cache: it was in the key once. "Failed" is only concluded from a write that committed,
-- which the service ran on the value it holds.
local SessionTypes = require("./SessionTypes")
local saveTransform = require("./saveTransform")

local function resolveUnknown(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    seen: saveTransform.Seen,
    committed: boolean
)
    local pending = session.unresolved
    if #pending == 0 then
        return
    end
    local left: { number } = {}
    session.unresolved = left
    local stored = seen.stored
    for _, revision in pending do
        if stored ~= nil and stored == revision then
            session.savedRevision = math.max(session.savedRevision, revision)
            context.signals.saveResolved.fire(session.id, revision, "Saved")
        elseif stored ~= nil and stored > revision then
            context.signals.saveResolved.fire(session.id, revision, "Unknown")
        elseif committed then
            context.signals.saveResolved.fire(session.id, revision, "Failed")
        else
            table.insert(left, revision)
        end
    end
end

return resolveUnknown
