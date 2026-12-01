-- Calls `act` at the `nth` committed write of `server` to `store` from now on, at the instant of
-- the commit. `act` must not yield; it may crash a server or add a fault.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local TradeTypes = require("./TradeTypes")

local function atWrite(stage: TradeTypes.Stage, server: string, store: string, nth: number, act: () -> ())
    local seen = 0
    local stop: (() -> ())? = nil
    stop = stage.world.watchCommits(function(commit: DataStoreTypes.Commit)
        if commit.writer == server and commit.store == store then
            seen += 1
            if seen == nth then
                if stop ~= nil then
                    stop()
                end
                act()
            end
        end
    end)
end

return atWrite
