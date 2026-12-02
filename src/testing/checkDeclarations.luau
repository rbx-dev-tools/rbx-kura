-- The one-line check of a game's declarations for a Lune spec (requirement A15): it runs the
-- function that declares every slice and operation of the game on a test instance, so a collision
-- fails the game's checks before Studio opens, not at a server's start. Raises at the first
-- collision, naming both declarations: two slices with one key, two operations with one name (each
-- with the place it was declared), a slice named like the zone of an official module, or a move
-- between slices that cannot work (S6): a source or a label that does not exist, a label on the
-- last step of its slice, a cycle, a move with no totals into a slice that declares some.
--
--   checkDeclarations(function(playerData)
--       Inventory.declare(playerData)
--       Shop.declare(playerData)
--   end)
local PlayerDataTypes = require("../PlayerDataTypes")
local TestingFormat = require("./TestingFormat")
local callerSite = require("../libraries/callerSite")
local createMemoryWorld = require("./createMemoryWorld")
local createPlayerData = require("../core/store/createPlayerData")

local function checkDeclarations(declare: (playerData: PlayerDataTypes.PlayerData) -> ())
    local world = createMemoryWorld()
    local playerData = createPlayerData({
        services = world.server(TestingFormat.CHECK_SERVER),
        game = TestingFormat.CHECK_GAME,
        dataVersion = 1,
    })
    local realSlice = playerData.slice
    local checked = table.clone(playerData)
    checked.slice = function<T>(definition: PlayerDataTypes.SliceDefinition<T>): PlayerDataTypes.Slice<T>
        for _, owned in TestingFormat.MODULE_ZONES do
            if owned.zone == definition.key then
                error(
                    `the slice "{definition.key}" at {callerSite()} is named like the zone "{owned.zone}" `
                        .. `of the module {owned.module} (src/modules/{owned.module})`,
                    0
                )
            end
        end
        for _, owned in TestingFormat.MODULE_ZONE_PREFIXES do
            if string.sub(definition.key, 1, #owned.prefix) == owned.prefix then
                error(
                    `the slice "{definition.key}" at {callerSite()} is named like the zones "{owned.prefix}<kind>" `
                        .. `of the module {owned.module} (src/modules/{owned.module})`,
                    0
                )
            end
        end
        return realSlice(definition)
    end
    declare(checked)
    -- The checks that need every slice (S6, design 30.6): the first load seals the declarations,
    -- and raises on this test instance when the moves between slices cannot work.
    local loaded = playerData.loadAsync(TestingFormat.CHECK_USER)
    if not loaded.ok then
        error(`the declarations load no player: {loaded.reason}`, 0)
    end
    playerData.releaseAsync(loaded.value)
end

return checkDeclarations
