-- A new session of this server for one record, in the state "Loading": it holds nothing yet.
-- Each load makes a new session with a new id, "<jobId>#<n>" with n counting the loads of this
-- server, so a release can name the session it ends and never the one that came after.
local LibraryTypes = require("../../libraries/LibraryTypes")
local ServiceTypes = require("../services/ServiceTypes")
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
    -- Counted on the window every instance of this server shares (`createStore` hands it on),
    -- never per instance: two instances of one store name would otherwise name two sessions alike.
    local window: ServiceTypes.WriteWindow = services.writes or { sent = {}, pausedUntil = 0 }
    services.writes = window
    local load = (window.loads or 0) + 1
    window.loads = load
    local sessionId = buildSessionId(services.server.jobId, load)
    return {
        id = id,
        name = name,
        path = name.store .. "/" .. name.key,
        store = services.dataStores.get(name.store),
        -- The player whose data the record holds: named in the key info of every write (N6).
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
        savedZones = {},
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
        keyFacts = nil,
        ownerWrites = false,
        loaded = nil,
        ownerWrite = nil,
    }
end

return createSession
