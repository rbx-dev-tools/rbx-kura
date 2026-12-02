-- The game-pass module (requirement T7): a free trial never becomes a permanent good.
--
--   local passes = PlayerData.createGamePasses(playerData, {
--       passes = { vip = VIP_PASS_ID },
--       check = function(userId, passId)
--           local player = Players:GetPlayerByUserId(userId)
--           local ownership = MarketplaceService:GetPassOwnershipAsync(player, passId)
--           return { owned = ownership.Owned, active = ownership.Active }
--       end,
--   })
--   passes.onOwned("vip", grantVipSword, function(passId) return { passId = passId } end)
--   MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player)
--       passes.refresh(player.UserId)
--   end)
--   local stop = passes.observe(userId, "vip", function(status, active) end)
--
-- Every pass of a record is checked when it is loaded and when the game asks. `Owned` grants the
-- permanent good once per record: the operation and the pass id in the zone `passes` are one
-- change of memory, so they reach the key in the same write, and a record whose zone holds the
-- pass is owned even while a later check fails. `Active` without `Owned` is a trial: `active`
-- says yes for this session, nothing is written, and the next load asks again, since no event
-- marks the end of a trial (section 0). A failed check is tried again, then `Unknown`, which
-- neither grants nor takes away.
local GamePassFormat = require("./GamePassFormat")
local GamePassTypes = require("./GamePassTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local callGame = require("../../libraries/callGame")
local checkPass = require("./checkPass")
local createSignal = require("../../libraries/createSignal")
local mergePasses = require("./mergePasses")
local nextBackoff = require("../../libraries/nextBackoff")
local readPasses = require("./readPasses")

type Session = PlayerDataTypes.Session

-- Instantiated through a typed variable: one solver does not infer a pack from the call.
local createChanges: (
    raise: (message: string) -> (),
    yielded: ((message: string) -> ())?
) -> LibraryTypes.Signal<number, string, GamePassTypes.Status, boolean> =
    createSignal

local function createGamePasses(
    playerData: PlayerDataTypes.PlayerData,
    config: GamePassTypes.Config
): GamePassTypes.GamePasses
    local host = playerData.host
    local services = host.services
    local states: { [string]: GamePassTypes.SessionState } = {}
    local grants: { [string]: GamePassTypes.Grant } = {}
    -- What `observe` last told of each player and pass, "<status> <active>"; absent for `Unknown`
    -- and not active, the answer for a player with no session (design 32.5).
    local told: { [string]: string } = {}
    local changes = createChanges(services.report.fail, nil)
    local function tell(userId: number, name: string, current: GamePassTypes.Status, active: boolean)
        local key = `{userId} {name}`
        local now = if current == "Unknown" and not active then nil else `{current} {active}`
        if told[key] ~= now then
            if now == nil then
                told[key] = nil
            else
                told[key] = now
            end
            changes.fire(userId, name, current, active)
        end
    end
    for name, passId in config.passes do
        if type(passId) ~= "number" or passId % 1 ~= 0 or passId <= 0 then
            error(`gamePasses: the pass "{name}" needs a pass id, got {tostring(passId)}`, 2)
        end
    end

    host.register({
        name = GamePassFormat.PLUGIN_NAME,
        movesValue = true,
        zones = { GamePassFormat.ZONE },
        merge = function(_: string, stored: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            return mergePasses(stored, memory)
        end,
    })
    host.ended(function(session: Session)
        local state = states[session.sessionId]
        states[session.sessionId] = nil
        if state ~= nil then
            for _, cancel in state.retries do
                cancel()
            end
        end
        local userId = session.id
        if type(userId) == "number" then
            for name in config.passes do
                tell(userId, name, "Unknown", false)
            end
        end
    end)

    local function sessionOf(userId: number): Session?
        return host.sessionOf(host.recordOf(userId))
    end

    local function stateOf(session: Session): GamePassTypes.SessionState
        local state = states[session.sessionId] or { statuses = {}, refusals = {}, retries = {} }
        states[session.sessionId] = state
        return state
    end

    -- The permanent good of a pass now owned, once per record. A grant the core refused is tried
    -- again a few times while the session holds the record and the pass is still owned.
    local function grantOwned(session: Session, name: string, passId: number)
        local granted = readPasses(host.zone(session, GamePassFormat.ZONE))
        local key = tostring(passId)
        if granted[key] then
            return
        end
        local grant = grants[name]
        local state = stateOf(session)
        if grant ~= nil then
            local moved = grant(session)
            if not moved.ok then
                services.report.count(GamePassFormat.COUNT_GRANT_REFUSED, 1)
                services.report.warn(`gamePasses: the good of "{name}" was refused: {tostring(moved.reason)}`)
                local refusals = (state.refusals[name] or 0) + 1
                state.refusals[name] = refusals
                local steps = GamePassFormat.GRANT_RETRY_SECONDS
                if state.retries[name] == nil and refusals <= #steps then
                    local after = nextBackoff(
                        steps,
                        steps[#steps],
                        refusals,
                        GamePassFormat.GRANT_RETRY_JITTER,
                        services.random.next()
                    )
                    state.retries[name] = services.tasks.delay(after, function()
                        state.retries[name] = nil
                        if
                            host.isHeld(session)
                            and states[session.sessionId] == state
                            and state.statuses[name] == "Owned"
                        then
                            grantOwned(session, name, passId)
                        end
                    end)
                end
                return
            end
        end
        state.refusals[name] = nil
        -- A new table: a zone is replaced, never changed in place.
        granted[key] = true
        host.setZone(session, GamePassFormat.ZONE, granted)
        services.report.count(GamePassFormat.COUNT_GRANTED, 1)
    end

    local function refresh(userId: number): { [string]: GamePassTypes.Status }
        local session = sessionOf(userId)
        if session == nil then
            return {}
        end
        for name, passId in config.passes do
            local status: GamePassTypes.Status = checkPass(services, config.check, userId, passId)
            -- The check yielded: the record may have left this server meanwhile.
            if sessionOf(userId) ~= session or not host.isHeld(session) then
                return {}
            end
            stateOf(session).statuses[name] = status
            if status == "Owned" then
                grantOwned(session, name, passId)
            end
        end
        local state = states[session.sessionId]
        return if state ~= nil then table.clone(state.statuses) else {}
    end

    local function status(userId: number, name: string): GamePassTypes.Status
        if config.passes[name] == nil then
            error(`gamePasses: no pass is named "{name}"`, 2)
        end
        local session = sessionOf(userId)
        local state = if session ~= nil then states[session.sessionId] else nil
        return if state ~= nil then state.statuses[name] or "Unknown" else "Unknown"
    end

    local function owns(userId: number, name: string): boolean
        local current = status(userId, name)
        local session = sessionOf(userId)
        if current == "Owned" then
            return true
        elseif session == nil then
            return false
        end
        return readPasses(host.zone(session, GamePassFormat.ZONE))[tostring(config.passes[name])] == true
    end

    local function isActive(userId: number, name: string): boolean
        return owns(userId, name) or status(userId, name) == "Trial"
    end

    -- A check, then what changed told to the listeners of `observe` (design 32.5).
    local function refreshAndTell(userId: number): { [string]: GamePassTypes.Status }
        local statuses = refresh(userId)
        for name in config.passes do
            tell(userId, name, status(userId, name), isActive(userId, name))
        end
        return statuses
    end

    -- Every record loaded here is checked at once, so what a trial unlocks is recomputed at each
    -- load and never carried over from one.
    playerData.observe(function(id: PlayerDataTypes.Id): PlayerDataTypes.Cleanup?
        if type(id) == "number" then
            services.tasks.spawn(function()
                refreshAndTell(id)
            end)
        end
        return nil
    end)

    return {
        onOwned = function<A, R>(name: string, operation: PlayerDataTypes.Operation<A, R>, argsOf: (passId: number) -> A)
            local passId = config.passes[name]
            if passId == nil then
                error(`gamePasses: no pass is named "{name}"`, 2)
            elseif grants[name] ~= nil then
                error(`gamePasses: the pass "{name}" already has a good`, 2)
            end
            grants[name] = function(session: Session): PlayerDataTypes.Moved
                -- `argsOf` is game code (A12): one that raises or yields refuses this grant, which
                -- is tried again, and never stops the check of the other passes.
                local failure, args = callGame(true, argsOf, passId)
                if failure ~= nil then
                    return {
                        ok = false,
                        reason = failure.kind,
                        detail = failure,
                        value = nil,
                        deltas = {},
                        uniquesIn = {},
                        uniquesOut = {},
                        balances = {},
                    }
                end
                -- A pass is paid for: no `allow` hook of the game refuses its good (A14).
                return host.apply(session, operation.name, args, nil, "receipt")
            end
        end,
        refresh = refreshAndTell,
        status = status,
        owns = owns,
        active = isActive,
        observe = function(
            userId: number,
            name: string,
            listener: (status: GamePassTypes.Status, active: boolean) -> ()
        ): PlayerDataTypes.Cleanup
            local current: GamePassTypes.Status = status(userId, name)
            local stop = changes.connect(
                function(changed: number, pass: string, now: GamePassTypes.Status, active: boolean)
                    if changed == userId and pass == name then
                        listener(now, active)
                    end
                end
            )
            listener(current, isActive(userId, name))
            return stop
        end,
    }
end

return createGamePasses
