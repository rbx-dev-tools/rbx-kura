local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local mergeInbox = require("./mergeInbox")

local SOURCE = "player/u1234567890"

local function entry(seq: number): InboxTypes.Delivery
    return {
        from = SOURCE,
        to = "player/u2345678901",
        seq = seq,
        operation = "Coins.receiveGift",
        args = nil,
        amounts = { coins = 5 },
    }
end

local function save(memory: { [string]: unknown }): KuraTypes.SaveContext
    local session: KuraTypes.Session = { id = 1002, sessionId = "job#1", record = "player/u1002" }
    return { session = session, revision = 1, releases = false, memory = memory, written = true }
end

return function(spec: SpecTypes.Spec)
    spec.test("the inbox comes from the key, never from memory", function(expect)
        local stored = { [SOURCE .. "#2"] = entry(2) }
        local merged = mergeInbox("inbox", stored, { [SOURCE .. "#9"] = entry(9) }, save({}))
        expect.equal(merged, stored)
    end)

    spec.test("an entry leaves the inbox in the write that carries its mark", function(expect)
        local stored = { [SOURCE .. "#1"] = entry(1), [SOURCE .. "#2"] = entry(2), [SOURCE .. "#3"] = entry(3) }
        local merged = mergeInbox("inbox", stored, nil, save({ applied = { [SOURCE] = 2 } }))
        expect.equal(merged, { [SOURCE .. "#3"] = entry(3) })
        local emptied = mergeInbox("inbox", stored, nil, save({ applied = { [SOURCE] = 3 } }))
        expect.equal(emptied, nil, "an empty zone is removed from the record")
    end)

    spec.test("what the inbox holds that is not a delivery is kept", function(expect)
        local stored = { [SOURCE .. "#1"] = entry(1), note = "left by a tool" }
        local merged = mergeInbox("inbox", stored, nil, save({ applied = { [SOURCE] = 1 } }))
        expect.equal(merged, { note = "left by a tool" })
    end)

    spec.test("the outbox and the parked entries are the owner's", function(expect)
        local memory = { ["player/u2345678901#1"] = entry(1) }
        expect.equal(mergeInbox("outbox", { old = entry(7) }, memory, save({})), memory)
        expect.equal(mergeInbox("parked", { old = entry(7) }, memory, save({})), memory)
        expect.equal(mergeInbox("outbox", { old = entry(7) }, {}, save({})), nil)
        expect.equal(mergeInbox("outbox", { old = entry(7) }, nil, save({})), nil)
    end)

    spec.test("a sequence number never goes down", function(expect)
        local merged = mergeInbox("applied", { a = 5, b = 1 }, { a = 3, b = 2, c = 1 }, save({}))
        expect.equal(merged, { a = 5, b = 2, c = 1 })
        expect.equal(mergeInbox("sent", { a = 2 }, nil, save({})), { a = 2 })
        expect.equal(mergeInbox("sent", nil, nil, save({})), nil)
    end)

    spec.test("a partner the owner forgot stays forgotten, and a floor never goes down", function(expect)
        local forgot = save({ appliedFloor = 5, sentFloor = 4 })
        expect.equal(mergeInbox("applied", { a = 5, b = 6, c = 2 }, { c = 3 }, forgot), { b = 6, c = 3 })
        expect.equal(mergeInbox("sent", { a = 4, b = 7 }, {}, forgot), { b = 7 }, "a tool's partner above it stays")
        expect.equal(mergeInbox("appliedFloor", 7, 5, forgot), 7)
        expect.equal(mergeInbox("appliedFloor", 3, 5, forgot), 5)
        expect.equal(mergeInbox("sentFloor", nil, nil, forgot), nil)
    end)

    spec.test("the floor drops nothing from the inbox: only applied does", function(expect)
        local stored = { [SOURCE .. "#3"] = entry(3), ["player/u9#4"] = entry(4) }
        local merged = mergeInbox("inbox", stored, nil, save({ appliedFloor = 9, applied = { ["player/u9"] = 4 } }))
        expect.equal(merged, { [SOURCE .. "#3"] = entry(3) }, "an entry of a forgotten source waits to be credited")
    end)
end
