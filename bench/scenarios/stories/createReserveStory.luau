-- The story of the scenarios `reserveKept50` and `reserveKept100` (requirement E3): a full server
-- whose game makes its own data store requests, as many writes as the reserve leaves it
-- (`budgetReserve` of the 20 a player brings a minute) and twice as many reads, while tools
-- outside the game use the 300 writes a minute of the experience that no player brings. Players
-- leave and others join all along. The game's own requests grow to their rate over the ramp, as a
-- game's do while its players arrive: a read draws the counter of `UpdateAsync` too (Q9), so at
-- full rate from the first second they met the hundred loads in a budget of two minutes of a
-- server with no player, and the game's own reads overflowed the queue. The library has what is left: `checkBudgetReserve` counts its
-- writes in every minute of the span the story brackets (`reserveStart`, `reserveEnd`), and no
-- request of the server may meet a throttle code.
local AdapterTypes = require("../../adapters/AdapterTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")

local FIRST_USER = 1001
local RAMP_SECONDS = 60
local HOLD_SECONDS = 600
-- Every this many seconds a player leaves and another joins.
local CHURN_SECONDS = 15
local TOOLS = 5
local OWN_STORE = "bench.game.own"
local TOOL_STORE = "bench.tool"
local OWN_KEYS = 500

local function createReserveStory(players: number, reserve: number): (stage: ScenarioTypes.Stage) -> ()
    return function(stage: ScenarioTypes.Stage)
        local world = stage.world
        local history = world.history
        local server = world.addServer("A")
        local library: AdapterTypes.Library
        local sessions: { [number]: AdapterTypes.Session } = {}
        local held = 0
        local running = true

        local function join(userId: number)
            server.playerJoined(userId)
            server.spawn(function()
                local session = library.load(userId, {
                    onSave = function(result, saved, revision)
                        history.record({
                            kind = "save",
                            server = "A",
                            user = userId,
                            result = result,
                            value = saved,
                            id = revision,
                        })
                    end,
                    onSessionLost = function() end,
                    cancelled = function(): boolean
                        return false
                    end,
                })
                if session ~= nil then
                    sessions[userId] = session
                    held += 1
                end
            end)
        end

        local function leave(userId: number)
            local session = sessions[userId]
            if session ~= nil then
                sessions[userId] = nil
                server.spawn(function()
                    session.release()
                    held -= 1
                    server.playerLeft(userId)
                end)
            end
        end

        stage.onServer("A", function()
            library = stage.adapter.boot(server, { build = createBuild(), budgetReserve = reserve })
            for userId = FIRST_USER, FIRST_USER + players - 1 do
                join(userId)
            end
            -- The game's own requests, spread over each second: its writes take the whole reserve.
            local store = server.getDataStore(OWN_STORE)
            local writesPerSecond = reserve * 20 * players / 60
            server.spawn(function()
                local owed, count, elapsed = 0, 0, 0
                while running do
                    elapsed += 0.1
                    owed += writesPerSecond / 10 * math.min(1, elapsed / RAMP_SECONDS)
                    while owed >= 1 do
                        owed -= 1
                        count += 1
                        local key = `own{count % OWN_KEYS}`
                        server.spawn(function()
                            store:SetAsync(key, { count = count })
                        end)
                        for read = 1, 2 do
                            server.spawn(function()
                                store:GetAsync(`read{(count * 2 + read) % OWN_KEYS}`)
                            end)
                        end
                    end
                    server.sleep(0.1)
                end
            end)
        end)
        -- The tools: servers with no player, each within its own rate of 60 requests a minute.
        for index = 1, TOOLS do
            local name = `T{index}`
            local tool = world.addServer(name)
            local store = tool.getDataStore(TOOL_STORE)
            tool.spawn(function()
                local count = 0
                while running do
                    count += 1
                    store:SetAsync(`tool{index}`, { count = count })
                    tool.sleep(1.05)
                end
            end)
        end

        stage.sleep(RAMP_SECONDS)
        history.record({ kind = "reserveStart", server = "A", amount = players, detail = tostring(reserve) })
        local next = FIRST_USER + players
        local leaving = FIRST_USER
        for _ = 1, HOLD_SECONDS / CHURN_SECONDS do
            stage.sleep(CHURN_SECONDS)
            stage.onServer("A", function()
                leave(leaving)
                join(next)
            end)
            leaving += 1
            next += 1
        end
        stage.sleep(CHURN_SECONDS)
        history.record({ kind = "reserveEnd", server = "A", amount = held })
        running = false
        stage.onServer("A", function()
            for userId in sessions do
                leave(userId)
            end
            while held > 0 do
                server.sleep(0.25)
            end
        end)
    end
end

return createReserveStory
