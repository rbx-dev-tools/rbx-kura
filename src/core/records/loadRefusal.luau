-- Why `loadAsync` must not load a slot or a member record now (N7, design 29.3): "WrongKind"
-- for a kind the game did not declare, "NotLoaded" when this server does not hold the profile of
-- its player, "NotListed" when the profile's index has no "ready" entry for it. A quiet load (a
-- tool) skips the last two. Nil for a profile, a world record, or a record that may load.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local heldSession = require("./heldSession")
local kindOf = require("../naming/kindOf")
local ownedRecord = require("./ownedRecord")
local readIndex = require("./readIndex")

local function loadRefusal(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id,
    mode: PlayerDataTypes.LoadMode
): PlayerDataTypes.Reason?
    local kind = kindOf(id)
    if kind ~= "slot" and kind ~= "member" then
        return nil
    end
    local owned: RecordsTypes.Owned?, wrong: PlayerDataTypes.Reason? = ownedRecord(context, id)
    if owned == nil then
        return wrong or "WrongKind"
    elseif mode == "quiet" then
        return nil
    end
    local profile = heldSession(context, owned.userId)
    if profile == nil then
        return "NotLoaded"
    end
    local entry = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])[owned.key]
    if entry == nil or entry.state ~= "ready" then
        return "NotListed"
    end
    return nil
end

return loadRefusal
