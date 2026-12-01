-- A validator made from a default value (requirement A2): a value passes when it has the shape of
-- the template (`findMismatch` says what that means), and the second function says where the
-- first mismatch is, for the refusal. Both share one weak cache of the frozen tables that already
-- passed, so an edit of a big slice checks its new tables only (design 19.4).
--
-- A map from ids to values has no fixed field: declare its default empty, or give `validate`.
local LibraryFormat = require("../../libraries/LibraryFormat")
local findMismatch = require("./findMismatch")

local function inferValidator(default: unknown): ((value: unknown) -> boolean, (value: unknown) -> string?)
    local passed: { [unknown]: unknown } = {}
    local function explain(value: unknown): string?
        return findMismatch(value, default, passed)
    end
    -- Set after the closure: the old solver gives `passed` the type of the metatable from here.
    setmetatable(passed, LibraryFormat.WEAK_KEYS)
    local function validate(value: unknown): boolean
        return explain(value) == nil
    end
    return validate, explain
end

return inferValidator
