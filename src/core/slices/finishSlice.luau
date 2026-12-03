-- The end of the load of one live slice (design 30.3, step 6), once its steps ran: fill from the
-- default, the slice's validator, then what the next save would write, the value through its last
-- serializer entry, checked by `isStorable` as an edit is checked, because `JSONDecode` keeps bytes that
-- are not UTF-8. Returns the value the session holds, or nil, the refusal and what went wrong.
--
-- A value its validator refuses after steps of this load is a "MigrationFailed" naming the last
-- step, which the validator checks (S5). With no step run, a value that only lacks fields of the
-- default inside its tables is a "MissingField" (A2). Otherwise it is "Corrupt" (I4), and so is a
-- value that
-- does not encode again or holds a buffer (checkSlice). A serializer or a validator that yields
-- refuses with "Yielded" (A12).
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local containsBuffer = require("../../libraries/containsBuffer")
local fillFromDefault = require("./fillFromDefault")
local findMissingField = require("./findMissingField")
local isStorable = require("../../libraries/isStorable")
local stepName = require("./stepName")

local function finishSlice(
    entry: SliceTypes.Entry,
    stepped: unknown,
    ran: number,
    detect: boolean
): (unknown, SliceTypes.LoadRefusal?, string?)
    local key = entry.key
    local value = fillFromDefault(stepped, entry.default, entry.reconcile)
    local refused, passed = callGame(detect, entry.validate, value)
    if refused ~= nil and refused.kind == "Yielded" then
        return nil, "Yielded", `slice "{key}" yielded in its validator: {refused.traceback}`
    elseif refused ~= nil or passed ~= true then
        -- Only fields of the default are missing when the deep fill alone makes the value pass:
        -- not corruption, so nothing is copied aside (A2). After steps, they are theirs to set (S5).
        if ran == 0 and not entry.reconcile then
            local missing = findMissingField(value, entry.default)
            if missing ~= nil then
                local again, passes = callGame(detect, entry.validate, fillFromDefault(value, entry.default, true))
                if again == nil and passes == true then
                    return nil, "MissingField", `{key}: {missing} is missing`
                end
            end
        end
        local explain = entry.explain
        local mismatch = if refused == nil and explain ~= nil then explain(value) else nil
        if
            mismatch ~= nil
            and ran > 0
            and not entry.reconcile
            and string.find(mismatch, "%.[^:]*: .* got nothing$") ~= nil
        then
            -- A field missing inside a nested table: only `reconcile` fills there (A2).
            mismatch ..= "; a field added inside a nested table of the default is filled with reconcile = true"
        end
        local because = if refused ~= nil
            then `: it raised {refused.traceback}`
            elseif mismatch ~= nil then ` ({mismatch})`
            else ""
        if ran > 0 then
            -- The validator of the slice checks the last step (S5).
            local last = #entry.migrations
            return nil,
                "MigrationFailed",
                `{stepName(key, last, entry.migrations[last].label)}: the slice's validator refuses what it produced{because}`
        elseif refused ~= nil then
            return nil, "Corrupt", `slice "{key}" raised in its validator{because}`
        end
        return nil, "Corrupt", `slice "{key}" does not pass its validator{because}`
    end
    -- What the next save would write: the value through its last serializer, as an edit is checked.
    local again: unknown = value
    local encode = entry.serialize
    if encode ~= nil then
        local encodeFailure, encoded = callGame(detect, encode, value)
        if encodeFailure ~= nil then
            return nil,
                if encodeFailure.kind == "Yielded" then "Yielded" else "Corrupt",
                `slice "{key}" does not encode again once decoded: {encodeFailure.traceback}`
        end
        again = encoded
    end
    local storable, notStorable = isStorable(again)
    if not storable then
        return nil, "Corrupt", `slice "{key}" holds, once decoded, {notStorable or "a value a data store refuses"}`
    elseif containsBuffer(value) then
        -- A live value holds no buffer (checkSlice): a step of the game turns one into what the
        -- slice holds now, such as a string for serializers.bytes.
        return nil, "Corrupt", `slice "{key}" holds a buffer in its live value`
    end
    return value, nil, nil
end

return finishSlice
