-- The marks the tasks of a run leave for each other, in a store of that run: a task writes a
-- mark when a step is done, and another waits for it by reading the key without the cache. With
-- the clocks of each server, this is all that coordinates the tasks: they share nothing else.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local asTable = require("../../src/libraries/asTable")

local function createSync(engine: CoreRunTypes.Engine, store: string): CoreRunTypes.Sync
    local services = engine.services
    local port = services.dataStores.get(store)

    local function mark(name: string, value: string?): boolean
        for _ = 1, CoreRunFormat.MARK_TRIES do
            local ok = pcall(function()
                port:SetAsync(name, { value = value or "set" })
            end)
            if ok then
                return true
            end
            services.tasks.wait(1)
        end
        return false
    end

    local function peek(name: string): string?
        local ok, stored = pcall(function(): unknown
            return (services.dataStores.getFresh(store, name))
        end)
        local fields = if ok then asTable(stored) else nil
        local value = if fields then fields.value else nil
        return if type(value) == "string" then value else nil
    end

    local function await(name: string, seconds: number): string?
        local stop = services.clocks.clock() + seconds
        while true do
            local value = peek(name)
            if value ~= nil or services.clocks.clock() >= stop then
                return value
            end
            services.tasks.wait(CoreRunFormat.SYNC_POLL_SECONDS)
        end
    end

    return { mark = mark, peek = peek, await = await }
end

return createSync
