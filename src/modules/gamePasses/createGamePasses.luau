-- The game-pass module (requirement T7): a free trial never becomes a permanent good.
--
--   local GamePasses = require(ServerStorage.PlayerData.modules.gamePasses)
--   local passes = GamePasses.createGamePasses(playerData, {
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
local PlayerDataTypes = require("../../PlayerDataTypes")
local checkPass = require("./checkPass")
local mergePasses = require("./mergePasses")
local readPasses = require("./readPasses")

type Session = PlayerDataTypes.Session

local function createGamePasses(
    playerData: PlayerDataTypes.PlayerData,
    config: GamePassTypes.Config
): GamePassTypes.GamePasses
    local host = playerData.host
    local services = host.services
    local states: { [string]: GamePassTypes.SessionState } = {}
    local grants: { [string]: GamePassTypes.Grant } = {}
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
        states[session.sessionId] = nil
    end)

    local function sessionOf(userId: number): Session?
        return host.sessionOf(host.recordOf(userId))
    end

    -- The permanent good of a pass now owned, once per record.
    local function grantOwned(session: Session, name: string, passId: number)
        local granted = readPasses(host.zone(session, GamePassFormat.ZONE))
        local key = tostring(passId)
        if granted[key] then
            return
        end
        local grant = grants[name]
        if grant ~= nil then
            local moved = grant(session)
            if not moved.ok then
                services.report.count(GamePassFormat.COUNT_GRANT_REFUSED, 1)
                services.report.warn(`gamePasses: the good of "{name}" was refused: {tostring(moved.reason)}`)
                return
            end
        end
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
            local status = checkPass(services, config.check, userId, passId)
            -- The check yielded: the record may have left this server meanwhile.
            if sessionOf(userId) ~= session or not host.isHeld(session) then
                return {}
            end
            local state = states[session.sessionId] or { statuses = {} }
            states[session.sessionId] = state
            state.statuses[name] = status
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

    -- Every record loaded here is checked at once, so what a trial unlocks is recomputed at each
    -- load and never carried over from one.
    playerData.observe(function(id: PlayerDataTypes.Id): PlayerDataTypes.Cleanup?
        if type(id) == "number" then
            services.tasks.spawn(function()
                refresh(id)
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
                -- A pass is paid for: no `allow` hook of the game refuses its good (A14).
                return host.apply(session, operation.name, argsOf(passId), nil, "receipt")
            end
        end,
        refresh = refresh,
        status = status,
        owns = owns,
        active = function(userId: number, name: string): boolean
            return owns(userId, name) or status(userId, name) == "Trial"
        end,
    }
end

return createGamePasses
