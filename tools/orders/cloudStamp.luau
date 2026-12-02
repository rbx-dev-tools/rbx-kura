-- The stamp the order tool leaves in `meta.written` (I5): its own build name and place 0, so a
-- reader of the record sees the last write came from outside the game, and the time of the call,
-- in seconds since the Unix epoch (`os.time()`).
local CloudOrderFormat = require("./CloudOrderFormat")
local RecordTypes = require("../../src/core/record/RecordTypes")

local function cloudStamp(now: number): RecordTypes.Written
    -- Never an owner write (A20): the fold never takes the stamp of an order for the player's.
    return { build = CloudOrderFormat.BUILD, server = CloudOrderFormat.SERVER, place = 0, at = now, owner = false }
end

return cloudStamp
