-- Types of the copy-on-write draft of option C (docs/immutability.md), in the manner of Immer.
--
-- A draft is an empty, frozen table with a metatable. Its only raw key holds its state, so that
-- `pairs`, `next` and `ipairs`, which skip metamethods, meet the state and raise instead of
-- iterating nothing (see DraftFormat.MISUSE). Every field of a state is always set: a read of an
-- absent one would reach that raising metatable.

export type Table = { [unknown]: unknown }

export type Scope = {
    states: { State },
    metatable: Table,
    created: number, -- drafts made in this scope, for the measures
}

export type State = {
    base: Table, -- the value the draft stands for, never changed
    current: Table, -- the base, then its shallow copy once a nested table was reached or a field changed
    copied: boolean,
    modified: boolean,
    parent: State | false,
    scope: Scope,
    revoked: boolean,
    final: Table, -- the finished value, once `finished`
    finished: boolean,
    proxy: Table, -- the draft itself: a `table.clone` of it carries the state but is not it
}

return nil
