-- Releases, in parallel, every slot and member record of a player this server holds (N7), and
-- waits for all of them: what the release of the profile and a teleport do first (design 29.3),
-- inside the bound of a release, each with the reason of the profile's (A30). True when every release ended with the record saved. Yields.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("../session/SessionTypes")
local ownerOf = require("../naming/ownerOf")
local startRelease = require("../session/startRelease")
local subjectOf = require("../naming/subjectOf")

local function releaseOwned(context: SessionTypes.Context, userId: number, reason: SessionTypes.ReleaseReason): boolean
    local gates: { LibraryTypes.Gate<SessionTypes.Answer> } = {}
    local saved = true
    local owned: { SessionTypes.Session } = {}
    for id, session in context.held do
        if type(id) == "string" and ownerOf(subjectOf(id)) == userId then
            table.insert(owned, session)
        end
    end
    for _, session in owned do
        local release = startRelease(context, session, reason)
        if release ~= nil then
            table.insert(gates, release)
        elseif session.endOutcome ~= "Saved" then
            saved = false
        end
    end
    for _, gate in gates do
        if gate.awaitAsync().outcome ~= "Saved" then
            saved = false
        end
    end
    return saved
end

return releaseOwned
