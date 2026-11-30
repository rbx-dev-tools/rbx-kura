-- The plug-in interface of design 11.1, as the modules need it. The core does not ship its own
-- yet (`core/store/PluginTypes.luau`): until it does, a module is written against this file, and
-- every type here keeps the shape the core gives the same notion, so the real instance fits.
--
-- Two things are added to the interface of the design, because a module cannot work without
-- them: `snapshot`, which is how the owner zones "as memory has them" reach a save, and the
-- contents of `SaveContext`.

-- A user id, or the id of another kind of record.
export type Id = number | string

export type SaveOutcome = "Saved" | "NotOwned" | "Failed" | "Unknown"

-- One hold of this server on one record.
export type Session = { id: Id, sessionId: string }

-- The write 2 a merge runs in.
export type SaveContext = { session: Session, revision: number, releases: boolean }

export type Plugin = {
    name: string,
    -- The fields of `meta` it owns.
    zones: { string },
    -- What memory holds for a zone, taken when a save takes its snapshot. Never yields. The value
    -- must not change afterwards: return a copy.
    snapshot: ((session: Session, zone: string) -> unknown)?,
    -- Pure, never yields. Runs inside write 2: what the zone becomes in this write, from the
    -- stored zone and the snapshot of memory. The service may run it several times.
    merge: (zone: string, stored: unknown, memory: unknown, save: SaveContext) -> unknown,
    -- After a write 2 whose outcome is known, with the zones as that transform saw them.
    afterSave: ((session: Session, outcome: SaveOutcome, seen: { [string]: unknown }) -> ())?,
    -- During a load, after write 1 and before `loaded`. May yield. False fails the load, and the
    -- session is released without any change to the zones.
    resolveOnLoad: ((session: Session, seen: { [string]: unknown }) -> boolean)?,
    -- A reason to refuse value exits, for the whole record or for one slice.
    exitBlocked: ((session: Session, slice: string?) -> string?)?,
    -- Before the releases of a shutdown. May yield, within the close budget.
    beforeClose: (() -> ())?,
}

return nil
