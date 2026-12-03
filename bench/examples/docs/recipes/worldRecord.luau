-- Recipes page: a record that belongs to no player, a world held by the server that runs it, with
-- what it holds of value in a slice of its record.
local DocsTypes = require("../DocsTypes")

return function(Kura: DocsTypes.Library)
    --- page
    --- piece hold
    type Settings = { name: string, regions: { string } }

    -- A second store, with a name of its own: its records are worlds, not players.
    local worlds = Kura.createStore({ storeName = "worlds" })
    local settings = worlds.slice<<Settings>>({ key = "settings", default = { name = "", regions = {} } })

    -- The server that runs the world loads it, with no player on it. Yields. Kura releases it when
    -- the server shuts down; `worlds.releaseAsync(loaded.value)` releases it before.
    local function openWorld(worldId: string): boolean
        return worlds.loadAsync(worldId).ok -- a string id: "w-1234"
    end

    -- One slice of a world this server does not hold: one read, never a write. Yields.
    local function regionsOf(worldId: string): { string }?
        local view = worlds.viewAsync(worldId)
        if not view.ok or not view.value.exists then
            return nil
        end
        local data = view.value.read(settings)
        return if data ~= nil then data.regions else nil
    end
    --- end piece

    --- piece chest
    type Chest = { items: { [string]: boolean } }

    -- What a world holds of value (a chest's contents, an item left on the ground) is a slice of its
    -- record that declares it.
    local chest = worlds.slice<<Chest>>({
        key = "chest",
        default = { items = {} },
        valuables = {
            items = function(data: Chest): { [string]: boolean }
                return data.items
            end,
        },
    })

    local putInChest = chest.operation({
        name = "Chest.put",
        run = function(data, item: string)
            local items = table.clone(data.items)
            items[item] = true
            return { items = items }, nil
        end,
    })
    --- end piece
    --- end

    return {
        worlds = worlds,
        settings = settings,
        chest = chest,
        putInChest = putInChest,
        openWorld = openWorld,
        regionsOf = regionsOf,
    }
end
