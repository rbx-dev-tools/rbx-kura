-- Recipes page: a record that belongs to no player, a world held by the server that runs it, and
-- the big bytes of its terrain kept in plain DataStore keys it points at.
local DocsTypes = require("../DocsTypes")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(Kura: DocsTypes.Library, game: any)
    --- page
    --- piece hold
    type Terrain = { hold: string, regions: { [string]: string } }

    -- A second store, with a name of its own: its records are worlds, not players.
    local worlds = Kura.createStore({ storeName = "worlds" })
    local terrain = worlds.slice<<Terrain>>({ key = "terrain", default = { hold = "", regions = {} } })

    local takeHold = terrain.operation({
        name = "Terrain.takeHold",
        run = function(data, token: string)
            return { hold = token, regions = data.regions }, nil
        end,
    })

    -- The server that runs the world loads it, with no player on it. Yields. Kura releases it when
    -- the server shuts down; `worlds.releaseAsync(loaded.value)` releases it before.
    local function openWorld(worldId: string): boolean
        local loaded = worlds.loadAsync(worldId) -- a string id: "w-1234"
        if not loaded.ok then
            return false
        end
        -- A token of this hold, made here and written by an operation.
        local token = string.sub(game:GetService("HttpService"):GenerateGUID(false), 1, 8)
        worlds.apply(worldId, takeHold, token)
        return true
    end
    --- end piece

    --- piece bytes
    local regionStore = game:GetService("DataStoreService"):GetDataStore("worldRegions")

    local pointTo = terrain.operation({
        name = "Terrain.pointTo",
        run = function(data, args: { region: string, key: string })
            local regions = table.clone(data.regions)
            regions[args.region] = args.key
            return { hold = data.hold, regions = regions }, nil
        end,
    })

    -- The bytes first, under a key named for this hold; then the record points at them. Yields.
    local function saveRegion(worldId: string, region: string, bytes: buffer): boolean
        local data = worlds.read(worldId, terrain)
        if data == nil then
            return false -- not held here
        end
        local key = `{worldId}/{region}/{data.hold}`
        if not pcall(regionStore.SetAsync, regionStore, key, bytes) then
            return false
        end
        return worlds.apply(worldId, pointTo, { region = region, key = key }).ok
    end

    -- One slice of a world this server does not hold: one read, never a write. Yields.
    local function regionsOf(worldId: string): { [string]: string }?
        local view = worlds.viewAsync(worldId)
        if not view.ok or not view.value.exists then
            return nil
        end
        local data = view.value.read(terrain)
        return if data ~= nil then data.regions else nil
    end
    --- end piece

    --- piece chest
    type Chest = { items: { [string]: boolean } }

    -- What a world holds of value (a chest's contents, an item left on the ground) is a slice of its
    -- record that declares it, never only a part of the region bytes.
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
        terrain = terrain,
        chest = chest,
        putInChest = putInChest,
        openWorld = openWorld,
        saveRegion = saveRegion,
        regionsOf = regionsOf,
    }
end
