-- Raises when a slice, live or retired, is declared for a kind of record the instance does not
-- declare (N7): `kind` absent, "player" and "world" are always known; "slot" and "member" only when
-- `kinds` declares them. `label` names the slice in the message.
local RecordsTypes = require("../records/RecordsTypes")

local function checkSliceKind(kinds: RecordsTypes.Kinds?, kind: unknown, label: string)
    local declared = kind == nil
        or kind == "player"
        or kind == "world"
        or (kind == "slot" and kinds ~= nil and kinds.slot ~= nil)
        or (kind == "member" and kinds ~= nil and kinds.member ~= nil)
    if not declared then
        error(
            `{label} is declared for the kind "{tostring(kind)}", which the instance does not declare in kinds (N7)`,
            0
        )
    end
end

return checkSliceKind
