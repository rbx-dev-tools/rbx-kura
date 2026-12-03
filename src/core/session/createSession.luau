-- A new session of this server for one record, in the state "Loading": it holds nothing yet.
-- Each load makes a new session with a new id, "<jobId>#<n>" with n counting the loads of this
-- server, so a release can name the session it ends and never the one that came after.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("./SessionTypes")
local buildSessionId = require("../naming/buildSessionId")
local createGate = require("../../libraries/createGate")
local nameRecord = require("../naming/nameRecord")
local ownerOf = require("../naming/ownerOf")
local readStamp = require("../../libraries/readStamp")
local recordName = require("../naming/recordName")
local subjectOf = require("../naming/subjectOf")

-- Instantiated through a typed variable: one solver does not infer T from a field's type.
local createEndGate: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<string> = createGate

local function createSession(context: SessionTypes.Context, id: SessionTypes.Id): SessionTypes.Session
    local services = context.services
    local isStudio = services.server.isStudio
    local name = nameRecord(context.naming, id, isStudio)
    context.loads += 1
    local sessionId = buildSessionId(services.server.jobId, context.loads)
    return {
        id = id,
        name = name,
        path = name.store .. "/" .. name.key,
        store = services.dataStores.get(name.store),
        -- The player whose data the record holds: named in the key info of every write (N6, N7).
        userId = ownerOf(subjectOf(id)),
        sessionId = sessionId,
        handle = { id = id, sessionId = sessionId, record = recordName(context.naming, id, isStudio) },
        epoch = 0,
        state = "Loading",
        loadPhase = "Reading",
        data = {},
        changed = {},
        versions = {},
        serializers = {},
        held = {},
        forms = {},
        scalarSizes = {},
        zones = {},
        revision = 0,
        savedRevision = 0,
        unresolved = {},
        releaseRevisions = {},
        lastOutcome = nil,
        leaseStart = nil,
        failures = 0,
        due = { from = readStamp(services.clocks), after = 0 },
        forcedSaves = {},
        recordBytes = nil,
        sizeWarned = false,
        savedAt = nil,
        lastSaveOutcome = nil,
        lane = nil,
        releaseGate = nil,
        releaseStart = nil,
        releaseReason = "Released",
        handoffSent = false,
        finalCollected = false,
        uncollected = {},
        superseded = false,
        canMoveValueAnnounced = false,
        cancelMoveTimer = nil,
        cancelSaveTimer = nil,
        ended = createEndGate(services.tasks.resume),
        endOutcome = "NotOwned",
        cleanups = {},
        replay = nil,
        sessions = 0,
        isNew = false,
        cleared = false,
        keyFacts = nil,
        ownerWrites = false,
        loaded = nil,
        ownerWrite = nil,
    }
end

return createSession
