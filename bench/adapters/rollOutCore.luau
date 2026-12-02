-- The tool `rollOut` of the core's adapter (capability `twoStep`, requirement S3, design 30.5): turns
-- on the switch of the newest pair of versions of every slice of a build, as the tool of the page
-- "Deploying a format change" does, from `store.schema()` of an instance that declares the
-- build's slices. For a rollback, `back` is an instance of the build rolled back to: the switches
-- of the build that are not switches of `back` are turned off, and those of `back` on, so a slice
-- both builds write in the same pair keeps its switch. The other switches of the key stay as they
-- are. Yields. True once the key is written.
local KuraTypes = require("../../src/KuraTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SwitchFormat = require("../../src/modules/switches/SwitchFormat")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local buildName = require("../../src/core/naming/buildName")

local function rollOutCore(
    server: WorldTypes.Server,
    naming: NamingTypes.Context,
    build: KuraTypes.Store,
    back: KuraTypes.Store?
): boolean
    local switchStore = buildName(naming, SwitchFormat.STORE_KIND, nil, false).store
    local changes: { [string]: boolean } = {}
    for _, pair in build.schema() do
        changes[pair.switch] = back == nil
    end
    if back ~= nil then
        for _, pair in back.schema() do
            changes[pair.switch] = true
        end
    end
    server.getDataStore(switchStore):UpdateAsync(SwitchFormat.KEY, function(old: unknown): unknown
        local switches: { [unknown]: unknown } = table.clone(asTable(old) or {})
        for name, on in changes do
            switches[name] = on
        end
        return switches
    end)
    return true
end

return rollOutCore
