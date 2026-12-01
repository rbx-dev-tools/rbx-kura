-- The figures of the request budget (requirements section 0 and E3, design 23.4). The rates are
-- those of Roblox's "Error codes and limits" page as read on 2026-12-01; the library's own choices
-- are named as such.

return table.freeze({
    -- What a connected player adds to the write budget of the experience, per minute.
    WRITES_PER_PLAYER = 20,
    -- What every experience has a minute whatever its players are. All its servers and every Open
    -- Cloud tool share it, and one server cannot know its part: a server never adds it to what
    -- its players bring. It is the least a server measures itself against (`createBudget`): under
    -- fifteen players a handful of saves that cannot wait would otherwise fill the allowance and
    -- stretch the renewals with no pressure on any budget, which the bench showed as more data
    -- lost by a crash and more transfers in doubt on small servers.
    EXPERIENCE_BASE = 300,
    -- The default rate of a server for each request type, per minute: 60 + 40 x its players.
    SERVER_BASE = 60,
    SERVER_PER_PLAYER = 40,
    -- The library's own choice: the share of each budget left to the game (`budgetReserve`). The
    -- renewals take a third of what a player brings (6.7 of 20 writes a minute at a period of 10 s
    -- with its jitter, 26.3 % measured on the bench), a join and a leave one write each: half is
    -- enough for the library with room for the saves a game asks for, and leaves the game the
    -- other half and the whole base of the experience.
    RESERVE = 0.5,
    -- What a limit computed from the reserve may be short of the whole number it stands for.
    ROUNDING = 1e-6,
    -- The library counts its own writes over this long.
    WINDOW_SECONDS = 60,
    -- Of its allowance, what the periodic saves may fill: those that carry changes, and under
    -- them the renewals with nothing changed. The rest is kept for the writes that cannot wait (a
    -- load, a release, a save at the end of its stretch), which are counted and never held back:
    -- on the bench, a full server with a reserve too large for its renewals went over its
    -- allowance by 3 % without this room, and stays under it with it (`reserveKept100`).
    CHANGED_SHARE = 0.95,
    RENEWAL_SHARE = 0.85,
    -- A server budget is left with `budgetReserve` of what it refills in this long: the game's own
    -- requests then never find it empty behind the library's.
    SERVER_FLOOR_SECONDS = 10,
    -- How long a request that waits for a server budget waits before it looks again, and the least
    -- any wait lasts: a low budget is never polled in a loop.
    RECHECK_SECONDS = 2,
    LEAST_WAIT_SECONDS = 1,
    -- After a throttle code, every write that can wait waits this long: longer and with more
    -- jitter for a code of the experience, whose budget every server and every tool draws on (E3).
    SERVER_PAUSE_SECONDS = 5,
    SERVER_PAUSE_JITTER = 0.25,
    EXPERIENCE_PAUSE_SECONDS = 20,
    EXPERIENCE_PAUSE_JITTER = 0.5,
    -- The saves a game may ask for one record in a minute (E6): one per renewal period, so a
    -- game that saves at every action costs no more than the renewals it replaces.
    FORCED_SAVES_PER_MINUTE = 6,
})
