-- Draws `count` jumps of a server's wall clock (`os.time`) and plays them from a thread of the
-- director: each at an instant within `SwarmFormat.CLOCK_JUMP_SPAN_SECONDS` of now, on the server
-- in slot 1 to `slots` at that instant (`serverAt`), by up to `CLOCK_JUMP_SECONDS` forward or
-- back. Every draw is made here, before the story goes on, so the story's own draws do not depend
-- on when the jumps fall. A server that crashed or closed by then is skipped.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local SwarmFormat = require("./SwarmFormat")
local WorldTypes = require("../sim/WorldTypes")

type Jump = { at: number, slot: number, seconds: number }

local function startClockJumps(
    world: WorldTypes.World,
    random: SimTypes.Prng,
    count: number,
    slots: number,
    serverAt: (slot: number) -> WorldTypes.Server?
)
    local jumps: { Jump } = {}
    local reach = SwarmFormat.CLOCK_JUMP_SECONDS
    for _ = 1, count do
        local at = random.range(0, SwarmFormat.CLOCK_JUMP_SPAN_SECONDS)
        local slot = random.integer(1, slots)
        local seconds = random.range(-reach, reach)
        table.insert(jumps, { at = at, slot = slot, seconds = seconds })
    end
    table.sort(jumps, function(a: Jump, b: Jump): boolean
        return a.at < b.at
    end)
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        local waited = 0
        for _, jump in jumps do
            world.sleep(jump.at - waited)
            waited = jump.at
            local server = serverAt(jump.slot)
            local status = if server ~= nil then server.status() else "closed"
            if server ~= nil and (status == "running" or status == "frozen") then
                server.jumpClock(jump.seconds)
            end
        end
    end)
end

return startClockJumps
