-- The stamp every writer of a record leaves in `meta.written`: whether the write is an owner's
-- (A20, design 29.5). Only write 2 of a player's session marks its own (`saveTransform`); every
-- other write, a deposit, an order, a fence, is not one, so the next fold never takes its stamp
-- for the owner's. The build, the server, the place and the time of a write are no longer stored
-- (2026-12-03): nothing read them, and an investigation finds them in what `applied` reports, which
-- carry the session (I5).
local RecordTypes = require("./RecordTypes")

local function stampWritten(): RecordTypes.Written
    return { owner = false }
end

return stampWritten
