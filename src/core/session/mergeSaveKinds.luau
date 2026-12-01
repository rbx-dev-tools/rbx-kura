-- What a queued request of a session's lane and a new one become (design 7.2): the more urgent of
-- the two. A release wins, then the write of a teleport, then a save asked for, which renews the
-- lease all the same (each carries the save); two renewals stay one.
local SessionTypes = require("./SessionTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function urgency(kind: SessionTypes.SaveKind): number
    if kind == "release" then
        return 4
    elseif kind == "teleport" then
        return 3
    elseif kind == "save" then
        return 2
    elseif kind == "renew" then
        return 1
    end
    return exhaustiveMatch(kind)
end

local function mergeSaveKinds(queued: SessionTypes.SaveKind, asked: SessionTypes.SaveKind): SessionTypes.SaveKind
    return if urgency(asked) > urgency(queued) then asked else queued
end

return mergeSaveKinds
