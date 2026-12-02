-- Types of the dropped items (requirement T1, design 11.3). An item on the ground never belongs
-- to memory alone: it stays in the record of whoever dropped it, marked as on the ground, until
-- someone picks it up, and the pick-up is a transfer from the dropper to the picker.
--
-- The mark is double. The game's own slice marks the item, through the `drop` operation, so the
-- item stays among the `uniques` of the record (I1) and the game cannot spend it. The zone
-- `meta.ground` lists it with what gives it back, so any later load can return it to its owner
-- without knowing the shape of the slice.
local InboxTypes = require("../inbox/InboxTypes")
local KuraTypes = require("../../KuraTypes")

-- `A` is what the two operations take, and what `drop` is then given for an item of the kind.
export type KindDefinition<A, D, R> = {
    -- Unique in the game, "Feature.noun".
    name: string,
    -- Marks the item as on the ground in its slice. It must move no total and no unique item.
    drop: KuraTypes.Operation<A, D>,
    -- The inverse of `drop`: the item is the owner's again.
    restore: KuraTypes.Operation<A, R>,
    -- Whose debit takes an item that is on the ground out of the dropper's slice, and whose
    -- credit gives it to the picker.
    transfer: InboxTypes.Transfer,
}

-- A kind as the module keeps it: the names of its operations.
export type Stored = { name: string, drop: string, restore: string, transfer: InboxTypes.Transfer }

-- A kind as the game holds it, for `drop`.
export type Kind<A> = {
    name: string,
    stored: Stored,
    -- Never called: it carries the type of the arguments of the kind's operations, so that `drop`
    -- checks what it is given against them.
    accepts: (args: A) -> (),
}

-- The stored shape of an entry of `meta.ground`, by item id: enough to give the item back.
export type Grounded = { kind: string, args: unknown }

-- An item on the ground of this server.
export type Dropped = {
    item: string,
    -- Who dropped it, and the session that held their record then.
    id: KuraTypes.Id,
    session: KuraTypes.Session,
    kind: Stored,
    args: unknown,
    -- Cancels the timer that gives it back.
    cancel: () -> (),
}

export type State = {
    host: KuraTypes.Host,
    inbox: InboxTypes.Inbox,
    kinds: { [string]: Stored },
    -- By item id. Server memory only: what it holds is also in the dropper's record.
    ground: { [string]: Dropped },
    returnSeconds: number,
    -- Items one record may have on the ground at once.
    maxItems: number,
}

export type Config = { returnSeconds: number?, maxItems: number? }

export type Drops = {
    kind: <A, D, R>(definition: KindDefinition<A, D, R>) -> Kind<A>,
    -- Puts an item of a held record on the ground of this server. `args` is what the three
    -- operations and the transfer of the kind are given. Never yields.
    drop: <A>(id: KuraTypes.Id, kind: Kind<A>, item: string, args: A) -> KuraTypes.Result<nil>,
    -- A transfer from the dropper to the picker. The debit is in memory at once.
    pickUp: (pickerId: KuraTypes.Id, item: string) -> KuraTypes.Pending<nil>,
    -- Gives an item back to whoever dropped it. Never yields.
    takeBack: (item: string) -> KuraTypes.Result<nil>,
    -- What lies on the ground of this server: item id -> who dropped it.
    onGround: () -> { [string]: KuraTypes.Id },
}

return nil
