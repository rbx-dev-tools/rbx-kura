-- The calls of the Studio MCP server tools that carry out one step of a scenario's plan, with the
-- Luau each eval call sends. Pure: the runner prints them (`lune run studio -- plan`), and the
-- agent that drives Studio makes them in order.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local HARNESS = `require({StudioFormat.LIVE_PATH}).harness`

local function describeAction(action: StudioTypes.Action, scenario: string, runId: string): { StudioTypes.Call }
    -- Each scenario has stores of its own, so the players -1, -2... of two scenarios never share
    -- a record.
    local testRun = `{runId}-{scenario}`
    if action.kind == "start" then
        return {
            {
                tool = "multiplayer_playtest",
                arguments = { action = "start", numPlayers = action.clients },
                note = `start a playtest with {action.clients} clients`,
            },
        }
    elseif action.kind == "solo" then
        return {
            {
                tool = "solo_playtest",
                arguments = { action = "start", mode = "play" },
                note = "start a solo playtest: one client, the Studio account itself",
            },
        }
    elseif action.kind == "soloStop" then
        return {
            {
                tool = "solo_playtest",
                arguments = { action = "stop" },
                note = "stop the solo playtest, or the arrival place Studio opened in its stead",
            },
        }
    elseif action.kind == "configure" then
        local sink = `http://{StudioFormat.SINK_HOST}:{StudioFormat.SINK_PORT}/`
        local code = table.concat({
            `local live = require({StudioFormat.LIVE_PATH})`,
            "local since = os.clock()",
            "while live.harness == nil and os.clock() - since < 30 do task.wait(0.25) end",
            `return live.harness and live.harness.configure("{testRun}", "{sink}")`,
        }, "\n")
        return {
            {
                tool = "eval_server_runtime",
                arguments = { code = code, timeout_s = 40 },
                note = 'create the game of the run: answers "real" or "memory", the storage it chose',
            },
        }
    elseif action.kind == "phase" then
        local names = `"{scenario}", "{action.phase}"`
        return {
            {
                tool = "eval_server_runtime",
                arguments = {
                    code = `return {HARNESS}.start({names})`,
                    wait_until = `{HARNESS}.finished({names})`,
                    timeout_s = action.seconds,
                },
                note = `run the phase {action.phase}: answers "started", then waits for its end (a teleport ends the wait with "the server peer is gone": read the sink)`,
            },
            {
                tool = "eval_server_runtime",
                arguments = { code = `return {HARNESS}.result({names})` },
                note = 'the verdict of the phase: passes when "ok" is true',
            },
        }
    elseif action.kind == "leave" then
        return {
            {
                tool = "multiplayer_playtest",
                arguments = { action = "leave_client", target = action.client },
                note = `{action.client} leaves: its player is removed from the server`,
            },
        }
    elseif action.kind == "add" then
        return {
            {
                tool = "multiplayer_playtest",
                arguments = { action = "add_players", numPlayers = action.clients },
                note = `{action.clients} new clients join`,
            },
        }
    elseif action.kind == "client" then
        local secret = StudioFormat.SECRET_PREFIX .. testRun
        local code = `return require({StudioFormat.CLIENT_SCAN_PATH})(game, "{secret}", {StudioFormat.STUDIO_COINS})`
        return {
            {
                tool = "eval_client_runtime",
                arguments = { target = action.client, code = code },
                note = `{action.client} looks for server-only data: passes when "ok" is true`,
            },
        }
    elseif action.kind == "stop" then
        return {
            {
                tool = "multiplayer_playtest",
                arguments = { action = "end" },
                note = "stop the playtest: the server runs its BindToClose callbacks",
            },
        }
    elseif action.kind == "sink" then
        return {
            {
                tool = "lune",
                arguments = { command = `lune run studio -- verdict {testRun} {scenario} {action.phase}` },
                note = "the verdict the closing server sent to the sink: exits with 0 when it passed",
            },
        }
    end
    return exhaustiveMatch(action.kind)
end

return describeAction
