-- The calls of an instance bound to one player (requirement A24): what `forPlayer(player)`
-- returns, so a script that holds a Player reads, applies and waits for that player's record
-- without passing `player.UserId` to each call. The smallest set that covers a script's daily
-- work: `read`, `apply`, the steps of `applyAll` and `applyAll` itself, and `waitForLoad`.
-- Every call goes through the instance, with the same rules and answers.
--
-- `applyAll` refuses with `SeveralRecords` a step built for another id, so a step made with the
-- instance's own `step(otherId, ...)` cannot change another player's record through this handle.
local PlayerDataTypes = require("../../PlayerDataTypes")

type Slice<T> = PlayerDataTypes.Slice<T>
type Operation<A, R> = PlayerDataTypes.Operation<A, R>
type Step = PlayerDataTypes.Step

local function createPlayerHandle(playerData: PlayerDataTypes.PlayerData, userId: number): PlayerDataTypes.PlayerHandle
    return {
        userId = userId,
        read = function<T>(slice: Slice<T>): T?
            return playerData.read(userId, slice)
        end,
        apply = function<A, R, T>(operation: PlayerDataTypes.Operation<A, R, T>, args: A): PlayerDataTypes.ApplyResult<R, T>
            return playerData.apply(userId, operation, args)
        end,
        step = function<A, R>(operation: Operation<A, R>, args: A): Step
            return playerData.step(userId, operation, args)
        end,
        edit = function<T>(slice: Slice<T>, change: (data: T) -> T?): Step
            return playerData.edit(userId, slice, change)
        end,
        applyAll = function(steps: { Step }): PlayerDataTypes.StepsResult
            for _, step in steps do
                if step.id ~= userId then
                    return { ok = false, reason = "SeveralRecords" }
                end
            end
            return playerData.applyAll(steps)
        end,
        waitForLoad = function(maxSeconds: number?): PlayerDataTypes.Result<PlayerDataTypes.Session>
            return playerData.waitForLoad(userId, maxSeconds)
        end,
    }
end

return createPlayerHandle
