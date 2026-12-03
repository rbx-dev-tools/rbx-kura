--!nocheck
--!nolint
-- The engine of the Studio harness over the real Roblox services: with `main.server.luau` and
-- `editTools.luau`, the only files of the Studio layer that name Roblox globals. Everything else is
-- plain Luau, given this table (bench/studio/StudioTypes.luau, `Engine`).
--
-- It is not analysed: the repository is checked against the standard Luau platform, which knows
-- none of the globals below. Keep it to the calls of the engine, with no logic of its own.
local AssetService = game:GetService("AssetService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local TeleportService = game:GetService("TeleportService")

local createRobloxServices = require(ServerStorage.src.core.services.createRobloxServices)

-- A data store call retried while the server throttles it: the cleanup of a run lists and
-- removes many keys in a row, past the list budget of a Studio server.
local function throttled(call, ...)
    for _ = 1, 20 do
        local ok, result = pcall(call, ...)
        if ok then
            return result
        elseif string.find(tostring(result), "Throttled", 1, true) == nil then
            error(result, 0)
        end
        task.wait(3)
    end
    return call(...)
end

local function pagesOf(pages, read)
    local out = {}
    while true do
        for _, item in pages:GetCurrentPage() do
            table.insert(out, read(item))
        end
        if pages.IsFinished then
            return out
        end
        throttled(pages.AdvanceToNextPageAsync, pages)
    end
end

local function robloxEngine()
    local sink = nil
    return {
        makeServices = function()
            -- `Enum` too: without it the services have no budget port (review m145, point 6).
            return createRobloxServices({
                engine = { game = game, task = task, Instance = Instance, Enum = Enum, warn = warn },
            })
        end,
        reachDataStores = function()
            local ok, problem = pcall(function()
                DataStoreService:GetDataStore("st.access"):GetAsync("probe")
            end)
            return ok, if ok then "" else tostring(problem)
        end,
        playerIds = function()
            local ids = {}
            for _, player in Players:GetPlayers() do
                table.insert(ids, player.UserId)
            end
            return ids
        end,
        publish = function(userId, stat, value)
            local player = Players:GetPlayerByUserId(userId)
            if player == nil then
                return
            end
            local stats = player:FindFirstChild("leaderstats")
            if stats == nil then
                stats = Instance.new("Folder")
                stats.Name = "leaderstats"
                stats.Parent = player
            end
            local shown = stats:FindFirstChild(stat)
            if shown == nil then
                shown = Instance.new("IntValue")
                shown.Name = stat
                shown.Parent = stats
            end
            shown.Value = value
        end,
        bindToClose = function(callback)
            game:BindToClose(callback)
        end,
        report = function(line)
            print(line)
            if sink ~= nil then
                pcall(HttpService.PostAsync, HttpService, sink, line)
            end
        end,
        setSink = function(url)
            sink = url
        end,
        placeIds = function()
            return pagesOf(AssetService:GetGamePlacesAsync(), function(place)
                return place.PlaceId
            end)
        end,
        listStores = function(prefix)
            return pagesOf(throttled(DataStoreService.ListDataStoresAsync, DataStoreService, prefix), function(info)
                return info.DataStoreName
            end)
        end,
        listKeys = function(store)
            local data = DataStoreService:GetDataStore(store)
            return pagesOf(throttled(data.ListKeysAsync, data), function(key)
                return key.KeyName
            end)
        end,
        removeKey = function(store, key)
            local data = DataStoreService:GetDataStore(store)
            throttled(data.RemoveAsync, data, key)
        end,
        budgets = function()
            local budgets = {}
            for _, kind in { "GetAsync", "SetIncrementAsync", "UpdateAsync" } do
                budgets[kind] = DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType[kind])
            end
            return budgets
        end,
        wallMillis = function()
            return DateTime.now().UnixTimestampMillis
        end,
        teleport = function(placeId, userId, data)
            local player = Players:GetPlayerByUserId(userId)
            if player == nil then
                error(`no player {userId} in this server`, 0)
            end
            local options = Instance.new("TeleportOptions")
            options:SetTeleportData(data)
            TeleportService:TeleportAsync(placeId, { player }, options)
        end,
        onTeleportFailed = function(failed)
            TeleportService.TeleportInitFailed:Connect(function(player, result, message)
                failed(player.UserId, `{result.Name}: {message}`)
            end)
        end,
        onJoined = function(joined)
            local function seen(player)
                joined(player.UserId, player:GetJoinData().TeleportData)
            end
            Players.PlayerAdded:Connect(seen)
            for _, player in Players:GetPlayers() do
                task.spawn(seen, player)
            end
        end,
        joinData = function(userId)
            local player = Players:GetPlayerByUserId(userId)
            return if player ~= nil then player:GetJoinData().TeleportData else nil
        end,
    }
end

return robloxEngine
