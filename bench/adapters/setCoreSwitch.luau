-- The tool `setSwitch` of the core's adapter with its modules (capability `switches`, requirement
-- X1): turns one switch of the key on or off, as a support tool or the command bar does, keeping
-- the others. The store is the one the naming of the game gives the switches. Yields. True once
-- the key is written.
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SwitchFormat = require("../../src/modules/switches/SwitchFormat")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local buildName = require("../../src/core/naming/buildName")

local function setCoreSwitch(server: WorldTypes.Server, naming: NamingTypes.Context, name: string, on: boolean): boolean
    local store = buildName(naming, SwitchFormat.STORE_KIND, nil, false).store
    server.getDataStore(store):UpdateAsync(SwitchFormat.KEY, function(old: unknown): unknown
        local switches: { [unknown]: unknown } = table.clone(asTable(old) or {})
        switches[name] = on
        return switches
    end)
    return true
end

return setCoreSwitch
