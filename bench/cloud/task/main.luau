--!nocheck
--!nolint
-- The script of the Luau execution task: the one file of the suite that names Roblox APIs. It
-- builds the engine of `bench/conformance/real/RealTypes.luau` from the real services and hands it
-- to `runOnServer`, which is plain Luau. The runner puts `local OPTIONS = { ... }` in front of it.
--
-- It is not analysed: the bench is checked against the standard Luau platform, which knows none of
-- the globals below. Keep it to one line per engine member, with no logic of its own.
local DataStoreService = game:GetService("DataStoreService")
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")
local TextService = game:GetService("TextService")

local createRobloxTextFilter = require(ServerStorage.src.modules.playerText.createRobloxTextFilter)
local runOnServer = require(ServerStorage.bench.conformance.real.runOnServer)

local uncached = Instance.new("DataStoreGetOptions")
uncached.UseCache = false

local engine = {
    getDataStore = function(name)
        return DataStoreService:GetDataStore(name)
    end,
    getUncached = function(name, key)
        return DataStoreService:GetDataStore(name):GetAsync(key, uncached)
    end,
    createGetOptions = function(useCache)
        local options = Instance.new("DataStoreGetOptions")
        options.UseCache = useCache
        return options
    end,
    createSetOptions = function(metadata)
        local options = Instance.new("DataStoreSetOptions")
        options:SetMetadata(metadata)
        return options
    end,
    listVersions = function(name, key)
        local pages = DataStoreService:GetDataStore(name):ListVersionsAsync(key, Enum.SortDirection.Ascending)
        local listed = {}
        while true do
            for _, item in pages:GetCurrentPage() do
                table.insert(listed, { version = item.Version, createdMs = item.CreatedTime, deleted = item.IsDeleted })
            end
            if pages.IsFinished then
                return listed
            end
            pages:AdvanceToNextPageAsync()
        end
    end,
    listKeys = function(name, prefix)
        local pages = DataStoreService:GetDataStore(name):ListKeysAsync(prefix, 50)
        local listed = {}
        while true do
            for _, item in pages:GetCurrentPage() do
                table.insert(listed, item.KeyName)
            end
            if pages.IsFinished then
                return listed
            end
            pages:AdvanceToNextPageAsync()
        end
    end,
    getVersion = function(name, key, version)
        return (DataStoreService:GetDataStore(name):GetVersionAsync(key, version))
    end,
    budget = function(requestType)
        return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType[requestType])
    end,
    spawn = function(fn)
        task.spawn(fn)
    end,
    wait = function(seconds)
        task.wait(seconds)
    end,
    clock = os.clock,
    spin = function(seconds)
        local stop = os.clock() + seconds
        -- selene: allow(empty_loop)
        while os.clock() < stop do
        end
    end,
    nowMs = function()
        return DateTime.now().UnixTimestampMillis
    end,
    encode = function(value)
        return HttpService:JSONEncode(value)
    end,
    decode = function(text)
        return HttpService:JSONDecode(text)
    end,
    compressZstd = function(bytes, level)
        return EncodingService:CompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd, level)
    end,
    zstdLevels = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22 },
    textFilter = createRobloxTextFilter(TextService, Enum.TextFilterContext),
    print = print,
}

-- selene: allow(undefined_variable)
return runOnServer(engine, OPTIONS)
