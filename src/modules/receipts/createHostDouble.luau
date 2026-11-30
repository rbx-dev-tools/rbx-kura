-- A stand-in for the core in the specs of the receipts module, until the core and its
-- `testing/createMemoryServices` exist: one server over a store the specs can share between
-- several, so a receipt can be replayed on another server.
--
-- It keeps what the module relies on and nothing else: a save takes its snapshot (the data and
-- the zones of the plug-ins) when it is asked for, a write that lands merges the zones inside
-- the write, value is frozen after a save that was not `Saved`, and a session that finds another
-- owner in the key ends. The outcome of each save is scripted by the spec.
local PluginTypes = require("../PluginTypes")
local ReceiptTypes = require("./ReceiptTypes")
local asTable = require("../../libraries/asTable")

type Id = PluginTypes.Id

-- The data of the test record: coins, and how many times each purchase was granted.
export type Wallet = { coins: number, grants: { [string]: number } }

export type Stored = { wallet: Wallet, zones: { [string]: unknown }, owner: string? }
export type Store = { [Id]: Stored }

-- "SavedThenRaised" lands and answers `Unknown`. "Unknown" and "Failed" do not land.
export type Scripted = "Saved" | "SavedThenRaised" | "Unknown" | "Failed" | "NotOwned"

export type GrantArgs = { purchaseId: string, coins: number }

type Held = { handle: PluginTypes.Session, wallet: Wallet, exits: boolean, cleanups: { ReceiptTypes.Cleanup } }

export type HostDouble = {
    host: ReceiptTypes.Host,
    -- Adds coins and counts the grant of the purchase. Refuses an amount that is not positive.
    grantCoins: ReceiptTypes.Operation<GrantArgs, number>,
    load: (id: Id) -> (),
    -- The session ends without a write: taken by another server, or lost.
    lose: (id: Id) -> (),
    -- Runs `beforeClose` of every plug-in.
    close: () -> (),
    -- The outcomes of the next saves, in order. A save with nothing scripted is `Saved`.
    script: (outcome: Scripted) -> (),
    -- While true, a save yields after its snapshot until `resume`.
    hold: (holding: boolean) -> (),
    -- Lets the oldest held save finish.
    resume: () -> (),
    wallet: (id: Id) -> Wallet?,
    saves: () -> number,
}

local function createHostDouble(store: Store, job: string): HostDouble
    local plugins: { PluginTypes.Plugin } = {}
    local binders: { (id: Id) -> ReceiptTypes.Cleanup? } = {}
    local sessions: { [Id]: Held } = {}
    local scripted: { Scripted } = {}
    local parked: { thread } = {}
    local holding = false
    local loads, saves = 0, 0

    local function finish(id: Id, session: Held)
        if sessions[id] == session then
            sessions[id] = nil
        end
        for _, cleanup in session.cleanups do
            cleanup()
        end
        session.cleanups = {}
    end

    local function recordOf(id: Id): Stored
        local stored = store[id]
        if stored ~= nil then
            return stored
        end
        local created: Stored = { wallet = { coins = 0, grants = {} }, zones = {}, owner = nil }
        store[id] = created
        return created
    end

    local function seenBy(stored: Stored): { [string]: unknown }
        return table.clone(stored.zones)
    end

    local function after(session: Held, outcome: PluginTypes.SaveOutcome, seen: { [string]: unknown })
        for _, plugin in plugins do
            if plugin.afterSave ~= nil then
                plugin.afterSave(session.handle, outcome, seen)
            end
        end
    end

    local function saveAsync(id: Id): PluginTypes.SaveOutcome
        local session = sessions[id]
        if session == nil then
            return "NotOwned"
        end
        saves += 1
        local wallet = session.wallet
        local memory: { [string]: unknown } = {}
        for _, plugin in plugins do
            for _, zone in plugin.zones do
                memory[zone] = if plugin.snapshot ~= nil then plugin.snapshot(session.handle, zone) else nil
            end
        end
        if holding then
            table.insert(parked, coroutine.running())
            coroutine.yield()
        end

        local outcome: Scripted = "Saved"
        if #scripted > 0 then
            outcome = scripted[1]
            table.remove(scripted, 1)
        end
        local stored = store[id]
        if outcome == "NotOwned" or stored == nil or stored.owner ~= session.handle.sessionId then
            finish(id, session)
            return "NotOwned"
        end
        if outcome == "Failed" or outcome == "Unknown" then
            session.exits = false
            after(session, outcome, {})
            return outcome
        end
        local seen = seenBy(stored)
        stored.wallet = wallet
        for _, plugin in plugins do
            for _, zone in plugin.zones do
                local save = { session = session.handle, revision = saves, releases = false }
                stored.zones[zone] = plugin.merge(zone, stored.zones[zone], memory[zone], save)
            end
        end
        if outcome == "SavedThenRaised" then
            session.exits = false
            after(session, "Unknown", seen)
            return "Unknown"
        end
        session.exits = true
        after(session, "Saved", seen)
        return "Saved"
    end

    local function apply<A, R>(id: Id, operation: ReceiptTypes.Operation<A, R>, args: A): ReceiptTypes.Result<R>
        local session = sessions[id]
        if session == nil then
            return { ok = false, reason = "NotLoaded" }
        end
        local fields = asTable(args)
        local purchaseId, coins = fields and fields.purchaseId, fields and fields.coins
        if operation.name ~= "Shop.grantCoins" or type(purchaseId) ~= "string" or type(coins) ~= "number" then
            return { ok = false, reason = "Invalid" }
        end
        if coins <= 0 then
            return { ok = false, reason = "Refused" }
        end
        local grants = table.clone(session.wallet.grants)
        grants[purchaseId] = (grants[purchaseId] or 0) + 1
        session.wallet = { coins = session.wallet.coins + coins, grants = grants }
        -- The double has one operation and its result is the new balance. The cast states what the
        -- core's registry guarantees for a real handle: the result has the type the handle carries.
        return { ok = true, value = (session.wallet.coins :: any) :: R }
    end

    local function load(id: Id)
        local previous = sessions[id]
        if previous ~= nil then
            finish(id, previous)
        end
        loads += 1
        local handle: PluginTypes.Session = { id = id, sessionId = `{job}#{loads}` }
        local stored = recordOf(id)
        stored.owner = handle.sessionId
        local session: Held = { handle = handle, wallet = stored.wallet, exits = true, cleanups = {} }
        for _, plugin in plugins do
            if plugin.resolveOnLoad ~= nil and not plugin.resolveOnLoad(handle, seenBy(stored)) then
                stored.owner = nil
                return
            end
        end
        sessions[id] = session
        for _, bind in binders do
            local cleanup = bind(id)
            if cleanup ~= nil then
                table.insert(session.cleanups, cleanup)
            end
        end
    end

    return {
        host = {
            plug = function(plugin: PluginTypes.Plugin)
                table.insert(plugins, plugin)
            end,
            apply = apply,
            exitsOpen = function(id: Id): boolean
                local session = sessions[id]
                return session ~= nil and session.exits
            end,
            saveAsync = saveAsync,
            observe = function(bind: (id: Id) -> ReceiptTypes.Cleanup?): ReceiptTypes.Cleanup
                table.insert(binders, bind)
                return function() end
            end,
        },
        grantCoins = { name = "Shop.grantCoins", slice = "wallet" },
        load = load,
        lose = function(id: Id)
            local session = sessions[id]
            if session ~= nil then
                finish(id, session)
            end
        end,
        close = function()
            for _, plugin in plugins do
                if plugin.beforeClose ~= nil then
                    plugin.beforeClose()
                end
            end
        end,
        script = function(outcome: Scripted)
            table.insert(scripted, outcome)
        end,
        hold = function(value: boolean)
            holding = value
        end,
        resume = function()
            local thread = table.remove(parked, 1)
            if thread ~= nil then
                local ok, problem = coroutine.resume(thread)
                if not ok then
                    error(debug.traceback(thread, tostring(problem)), 0)
                end
            end
        end,
        wallet = function(id: Id): Wallet?
            local session = sessions[id]
            return if session ~= nil then session.wallet else nil
        end,
        saves = function(): number
            return saves
        end,
    }
end

return createHostDouble
