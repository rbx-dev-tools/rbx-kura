-- Types of the game-pass module (requirement T7).
local PlayerDataTypes = require("../../PlayerDataTypes")

-- What the platform says of one pass for one player: `GetPassOwnershipAsync(player, passId)`,
-- `Owned` and `Active` (section 0 of the requirements). A free trial is active and not owned.
export type Ownership = { owned: boolean, active: boolean }

-- The check the game gives: may yield, may raise. A raise is tried again, then counts as not known.
export type Check = (userId: number, passId: number) -> Ownership

-- The status of one pass for one player, from the last check of this session.
--   Owned     bought: the permanent good is granted
--   Trial     a free trial is running: what it unlocks is on, nothing permanent is granted
--   None      neither
--   Unknown   the check failed after its tries, or has not answered yet: never read as `None`
export type Status = "Owned" | "Trial" | "None" | "Unknown"

export type Config = {
    check: Check,
    -- The passes the game sells, by a name of its choosing.
    passes: { [string]: number },
}

-- Applies the permanent good of one pass to the memory of a session.
export type Grant = (session: PlayerDataTypes.Session) -> PlayerDataTypes.Moved

-- What the module keeps for one session of this server, never stored.
export type SessionState = {
    statuses: { [string]: Status },
    -- The grants refused so far, by pass name, and the cancel of the retry that waits.
    refusals: { [string]: number },
    retries: { [string]: () -> () },
}

export type GamePasses = {
    -- The operation that gives the permanent good of a pass, applied once per record and only on
    -- `Owned`, never on a trial. A pass with no permanent good needs none. Before any load.
    onOwned: <A, R>(name: string, operation: PlayerDataTypes.Operation<A, R>, argsOf: (passId: number) -> A) -> (),
    -- Checks every declared pass of a held record again, and grants the permanent goods now
    -- owned. Yields. Done by itself when a record is loaded; a game calls it again on
    -- PromptGamePassPurchaseFinished, which fires for a trial as for a purchase.
    refresh: (userId: number) -> { [string]: Status },
    -- The status of the last check of this session; `Unknown` before it answered.
    status: (userId: number, name: string) -> Status,
    -- Whether the player may use what the pass unlocks now: bought, granted in the record, or in
    -- a trial. For what a trial unlocks, recomputed at each load and never stored.
    active: (userId: number, name: string) -> boolean,
    -- Whether the pass is bought: its permanent good was granted in the record, or the last check
    -- says `Owned`. Never true for a trial.
    owns: (userId: number, name: string) -> boolean,
    -- Calls `listener(status, active)` at once with what `status` and `active` answer, then each
    -- time either changes for this player: a check after a purchase, a revocation, a failed
    -- check, the end of the session (`Unknown`, false). Returns the function that stops it
    -- (design 32.5).
    observe: (
        userId: number,
        name: string,
        listener: (status: Status, active: boolean) -> ()
    ) -> PlayerDataTypes.Cleanup,
}

return nil
