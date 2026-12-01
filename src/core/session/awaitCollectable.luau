-- Holds a release back while a plug-in reserves a slice that has `beforeSave` collectors (design
-- 7.2, 11.4). Yields. The save that releases is the last call of those collectors: a slice it has
-- to skip loses what they still held (ammunition kept on an instance, a counter not flushed yet).
-- A reservation ends by itself, when the transaction it stands for is decided, so the release
-- waits for that: at most `RESERVED_RELEASE_SECONDS`, and never longer than the release has left.
--
-- The session is releasing meanwhile: its exits are closed and nothing changes its data, so the
-- wait lets nothing out. Whatever is still reserved at the end is skipped by the collection, and
-- collected by a later try of the release if there is one (`saveSession`).
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local changeRefusal = require("./changeRefusal")

-- Whether the collection of a save would have to skip a slice now.
local function wouldSkip(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if collectors ~= nil and #collectors > 0 and changeRefusal(context, session, key, nil) ~= nil then
            return true
        end
    end
    return false
end

local function awaitCollectable(context: SessionTypes.Context, session: SessionTypes.Session, left: () -> number)
    local services = context.services
    local waited = 0
    while
        session.state ~= "Ended"
        and waited < SessionFormat.RESERVED_RELEASE_SECONDS
        and left() > 0
        and wouldSkip(context, session)
    do
        if waited == 0 then
            services.report.count("release.heldForReserved", 1)
        end
        -- A wait that answers less than it was asked still counts for its whole: the bound is
        -- reached whatever the scheduler says.
        local slept = services.tasks.wait(SessionFormat.RESERVED_RELEASE_POLL_SECONDS)
        waited += math.max(slept, SessionFormat.RESERVED_RELEASE_POLL_SECONDS)
    end
end

return awaitCollectable
