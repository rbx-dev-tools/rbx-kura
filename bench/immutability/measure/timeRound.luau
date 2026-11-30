-- One timed round: `run` called `batch` times in a row. Gives the seconds it took and how much the
-- heap grew, in KB. Luau cannot force a collection (`gcinfo` only counts), so the round
-- pays for the garbage it makes, as a server would, and the growth is net of whatever the
-- collector freed meanwhile.
local function timeRound(run: () -> (), batch: number): (number, number)
    local heap = gcinfo()
    local started = os.clock()
    for _ = 1, batch do
        run()
    end
    local elapsed = os.clock() - started
    return elapsed, gcinfo() - heap
end

return timeRound
