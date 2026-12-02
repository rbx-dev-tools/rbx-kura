-- Holds a release back while a plug-in reserves a slice that has `beforeSave` collectors (design
-- 7.2, 11.4). Yields. The save that releases is the last call of those collectors: a slice it has
-- to skip loses what they still held (ammunition kept on an instance, a counter not flushed yet).
-- A reservation ends by itself, when the transaction it stands for is decided, so the release
-- waits for that as long as it safely can: at most one renewal period (`times.reservedWait`), so
-- that its write lands within the lease its last renewal began, and only while it has more than
-- `RELEASE_WRITE_SECONDS` left for that write (of `RELEASE_GIVE_UP_SECONDS`, or of what a
-- shutdown has left of its budget). A constant of 5 s was too short on a slow data store: a trade
-- prepared just before a shutdown was decided 5.5 s after the release began, and the release
-- wrote the record still prepared (bench, `restartAnnouncedSlowStore` seed 5 at 20 s).
--
-- The session is releasing meanwhile: value cannot move and nothing changes its data, so the
-- wait lets nothing out. Whatever is still reserved at the end is skipped by the collection, and
-- collected by a later try of the release if there is one (`saveSession`).
--
-- A teleport waits the same way before its one write (`teleportSession`), and has no later try:
-- the answer says whether every such slice is free now, and a teleport is cancelled when it is
-- not. The wait ends as soon as the session leaves the state it was found in.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local changeRefusal = require("./changeRefusal")
local stateOf = require("./stateOf")

-- Whether the collection of a save would have to skip a slice now.
local function wouldSkip(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if
            collectors ~= nil
            and #collectors > 0
            and session.data[key] ~= nil
            and changeRefusal(context, session, key, nil) ~= nil
        then
            return true
        end
    end
    return false
end

local function awaitCollectable(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    left: () -> number
): boolean
    local services = context.services
    local entered = session.state
    local waited = 0
    local free = not wouldSkip(context, session)
    local most = context.times.reservedWait
    while not free and stateOf(session) == entered and waited < most and left() > SessionFormat.RELEASE_WRITE_SECONDS do
        if waited == 0 then
            services.report.count("release.heldForReserved", 1)
        end
        -- A wait that answers less than it was asked still counts for its whole: the bound is
        -- reached whatever the scheduler says.
        local slept = services.tasks.wait(SessionFormat.RESERVED_RELEASE_POLL_SECONDS)
        waited += math.max(slept, SessionFormat.RESERVED_RELEASE_POLL_SECONDS)
        free = not wouldSkip(context, session)
    end
    return free
end

return awaitCollectable
