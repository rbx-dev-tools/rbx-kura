-- Gives back to its owner every item a loaded record lists as on the ground (the `resolveOnLoad`
-- of the plug-in). Never yields, never fails a load. Whatever ground the item lay on is gone:
-- the server that held the record crashed, or the session ended with the item not picked up.
--
-- An item whose kind this build does not declare, or whose `restore` refuses, stays listed and
-- marked: nothing is lost, and a later build gives it back.
local DropFormat = require("./DropFormat")
local DropTypes = require("./DropTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local readGround = require("./readGround")
local setGrounded = require("./setGrounded")

local function returnDrops(state: DropTypes.State, session: PlayerDataTypes.Session): boolean
    local host = state.host
    local grounded = readGround(host.zone(session, DropFormat.ZONE_GROUND))
    local items: { string } = {}
    for item in grounded do
        table.insert(items, item)
    end
    table.sort(items)
    for _, item in items do
        local entry = grounded[item]
        local kind = state.kinds[entry.kind]
        local restored = if kind ~= nil then host.apply(session, kind.restore, entry.args, nil, "restore") else nil
        if restored ~= nil and restored.ok then
            setGrounded(host, session, item, nil)
        else
            host.services.report.count("drops.notReturned", 1)
        end
    end
    return true
end

return returnDrops
