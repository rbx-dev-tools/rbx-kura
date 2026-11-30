-- A data store that passes every call to `inner` unchanged and hands each error it raises to
-- `note` before raising it again. The cases only say that a call fails; this is how a run on the
-- real service also brings back the exact texts.
local DataStoreTypes = require("../../fakes/DataStoreTypes")

local function createRecordingStore(
    inner: DataStoreTypes.DataStore,
    note: (op: string, message: string) -> ()
): DataStoreTypes.DataStore
    local function raise(op: string, problem: unknown): never
        note(op, tostring(problem))
        return error(problem, 0)
    end

    local self = {}

    function self.GetAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        options: DataStoreTypes.GetOptions?
    ): (unknown, DataStoreTypes.KeyInfo?)
        local value: unknown, info: DataStoreTypes.KeyInfo? = nil, nil
        local ok, problem = pcall(function()
            value, info = inner:GetAsync(key, options)
        end)
        if not ok then
            raise("GetAsync", problem)
        end
        return value, info
    end

    function self.SetAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        value: unknown,
        userIds: { number }?,
        options: DataStoreTypes.SetOptions?
    ): string
        local version = ""
        local ok, problem = pcall(function()
            version = inner:SetAsync(key, value, userIds, options)
        end)
        if not ok then
            raise("SetAsync", problem)
        end
        return version
    end

    function self.UpdateAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        transform: DataStoreTypes.Transform
    ): (unknown, DataStoreTypes.KeyInfo?)
        local value: unknown, info: DataStoreTypes.KeyInfo? = nil, nil
        local ok, problem = pcall(function()
            value, info = inner:UpdateAsync(key, transform)
        end)
        if not ok then
            raise("UpdateAsync", problem)
        end
        return value, info
    end

    function self.RemoveAsync(_: DataStoreTypes.DataStore, key: string): (unknown, DataStoreTypes.KeyInfo?)
        local value: unknown, info: DataStoreTypes.KeyInfo? = nil, nil
        local ok, problem = pcall(function()
            value, info = inner:RemoveAsync(key)
        end)
        if not ok then
            raise("RemoveAsync", problem)
        end
        return value, info
    end

    return self
end

return createRecordingStore
