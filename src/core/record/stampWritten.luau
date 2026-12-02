-- The build and the server of a write, stamped on every record by whoever writes it (I5). Not an
-- owner write: write 2 of a player's session marks its own (`saveTransform`, A20, design 29.5).
local RecordTypes = require("./RecordTypes")
local ServiceTypes = require("../services/ServiceTypes")

local function stampWritten(services: ServiceTypes.Services): RecordTypes.Written
    return {
        build = services.server.build,
        server = services.server.jobId,
        place = services.server.placeId,
        at = services.clocks.time(),
        owner = false,
    }
end

return stampWritten
