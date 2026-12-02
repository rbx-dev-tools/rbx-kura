-- Where the core keeps the shared values of the test game (capability `shared`, design 34.3), and
-- how the checker reads the game's value from what a shared key holds.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SharedFormat = require("../../src/modules/shared/SharedFormat")
local asTable = require("../../src/libraries/asTable")
local buildName = require("../../src/core/naming/buildName")
local readSharedKey = require("../../src/modules/shared/readSharedKey")

local function createCoreSharedLayout(naming: NamingTypes.Context): AdapterTypes.SharedLayout
    local function nameOf(kind: string, id: string): NamingTypes.Name
        return buildName(naming, SharedFormat.STORE_PREFIX .. kind, { kind = "world", id = id }, false)
    end
    return {
        guild = nameOf(CoreAdapterFormat.GUILD_KIND, CoreAdapterFormat.GUILD_ID),
        eggs = nameOf(CoreAdapterFormat.EGGS_KIND, CoreAdapterFormat.EGGS_ID),
        read = function(value: unknown): { [unknown]: unknown }?
            local stored = readSharedKey(value)
            return if stored ~= nil then asTable(stored.data) else nil
        end,
    }
end

return createCoreSharedLayout
