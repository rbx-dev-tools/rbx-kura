-- Runs `body` with the Roblox globals `game` and `Enum` set to fakes, as a server's scripts see
-- them, then puts back what they were (nil in Lune), even when `body` raises. For the specs of the
-- module pages whose code builds an adapter over the engine itself (`Kura.internal.findRobloxEngine`
-- reads these globals), with no option the page would have to show. Lune shares one table of
-- globals between the files it runs: the environment of the thread is that table. `getfenv` is
-- deprecated, and the only way to that table: `_G` is another table, which the engine finder
-- never reads.
--!nolint DeprecatedApi
local function withEngineGlobals(fakeGame: unknown, fakeEnum: unknown, body: () -> ())
    local globals = getfenv(0)
    local before, beforeEnum = globals.game, globals.Enum
    globals.game, globals.Enum = fakeGame, fakeEnum
    local ok: boolean, problem: unknown = pcall(body)
    globals.game, globals.Enum = before, beforeEnum
    if not ok then
        error(problem, 0)
    end
end

return withEngineGlobals
