-- The calls of an instance bound to one player (requirement A24): what `forPlayer(player)`
-- returns, so a script that holds a Player reads, applies and waits for that player's record
-- without passing `player.UserId` to each call. The smallest set that covers a script's daily
-- work: `read`, `apply`, the steps of `applyAll` and `applyAll` itself, and `waitForLoadAsync`.
-- Every call goes through the instance, with the same rules and answers.
--
-- `applyAll` refuses with `SeveralRecords` a step built for another id, so a step made with the
-- instance's own `step(otherId, ...)` cannot change another player's record through this handle.
local KuraTypes = require("../../KuraTypes")

type Slice<T> = KuraTypes.Slice<T>
type Operation<A, R> = KuraTypes.Operation<A, R>
type Step = KuraTypes.Step

local function createPlayerHandle(store: KuraTypes.Store, userId: number): KuraTypes.PlayerHandle
    return {
        userId = userId,
        read = function<T>(slice: Slice<T>): T?
            return store.read(userId, slice)
        end,
        apply = function<A, R, T>(operation: KuraTypes.Operation<A, R, T>, args: A): KuraTypes.ApplyResult<R, T>
            return store.apply(userId, operation, args)
        end,
        step = function<A, R>(operation: Operation<A, R>, args: A): Step
            return store.step(userId, operation, args)
        end,
        edit = function<T>(slice: Slice<T>, change: (data: T) -> T?): Step
            return store.edit(userId, slice, change)
        end,
        applyAll = function(steps: { Step }): KuraTypes.StepsResult
            for _, step in steps do
                if step.id ~= userId then
                    return { ok = false, reason = "SeveralRecords" }
                end
            end
            return store.applyAll(steps)
        end,
        waitForLoadAsync = function(maxSeconds: number?): KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.WaitReason>
            return store.waitForLoadAsync(userId, maxSeconds)
        end,
    }
end

return createPlayerHandle
