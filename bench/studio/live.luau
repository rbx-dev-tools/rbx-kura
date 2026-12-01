-- The harness of the playtest server, where the runner's eval calls find it. The server's entry
-- script (`place/main.server.luau`) puts it here; an eval call requires this module and gets the
-- same table, from the require cache of the server.
local StudioTypes = require("./StudioTypes")

local live: { harness: StudioTypes.Harness? } = { harness = nil }

return live
