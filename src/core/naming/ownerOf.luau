-- The player whose data a record holds (N6, N7): the user id of a profile, of a slot and of a
-- member record, and nil for a world, which no player owns alone. What the key info of a write
-- names, so Roblox's erasure tools find the record.
local NamingTypes = require("./NamingTypes")

local function ownerOf(subject: NamingTypes.Subject?): number?
    if subject == nil then
        return nil
    elseif subject.kind == "player" then
        return subject.userId
    elseif subject.kind == "slot" then
        return subject.userId
    elseif subject.kind == "member" then
        return subject.userId
    end
    return nil
end

return ownerOf
