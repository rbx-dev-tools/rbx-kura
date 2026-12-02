-- The fold of requirement A20 (design 29.5), the first step of every transform of the library on a
-- record: when the stored value was written by an owner (`meta.written.owner`, set by write 2 of a
-- player's session), the zone `meta.clock` takes the service's stamp of that write, the
-- `UpdatedTime` of the key info the transform was given, and the epoch of the session that made
-- it. Otherwise the value is returned as it is. So the stamp of an owner write enters the record
-- at the next write, whoever makes it, and a write of a third party (a deposit while the player is
-- away) never passes for the owner's.
--
-- It works on the stored value, before the transform reads it, and returns a new table when it
-- changes anything: the value the service gave is never changed in place. A value that is not a
-- record, or a key info with no stamp (or a stamp of 0), is returned as it is. A zone with no
-- count (written by a tool outside the library) starts from the epoch, as `countSession` would.
-- Pure, no yield.
-- `foldClock.spec` lists every call of `UpdateAsync` under `src` and fails on one that skips it.
local RecordFormat = require("./RecordFormat")
local ServiceTypes = require("../services/ServiceTypes")
local asTable = require("../../libraries/asTable")

local function foldClock(stored: unknown, info: ServiceTypes.KeyInfo?): unknown
    local fields = asTable(stored)
    local meta = if fields ~= nil then asTable(fields.meta) else nil
    local written = if meta ~= nil then asTable(meta.written) else nil
    local owner = if meta ~= nil then asTable(meta.owner) else nil
    if fields == nil or meta == nil or written == nil or owner == nil or written.owner ~= true or info == nil then
        return stored
    end
    local updated: unknown, epoch = info.UpdatedTime, owner.epoch
    -- A stamp of 0 is no stamp: a key info built by a tool that could not read the time.
    if type(updated) ~= "number" or updated <= 0 or type(epoch) ~= "number" then
        return stored
    end
    local clock: { [unknown]: unknown } = table.clone(asTable(meta[RecordFormat.CLOCK_ZONE]) or {})
    if type(clock.sessions) ~= "number" then
        clock.sessions = epoch
    end
    clock.ownerWrite = updated / 1000
    clock.epoch = epoch
    local foldedMeta = table.clone(meta)
    foldedMeta[RecordFormat.CLOCK_ZONE] = clock
    local folded = table.clone(fields)
    folded.meta = foldedMeta
    return folded
end

return foldClock
