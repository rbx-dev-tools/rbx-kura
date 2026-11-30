-- One scope per operation run on a draft: the shared metatable of its drafts and the list of
-- states to revoke at the end.
local DraftTypes = require("./DraftTypes")
local iterateDraft = require("./iterateDraft")
local measureDraft = require("./measureDraft")
local readDraft = require("./readDraft")
local writeDraft = require("./writeDraft")

local function createScope(): DraftTypes.Scope
    local metatable: DraftTypes.Table = {
        __index = readDraft,
        __newindex = writeDraft,
        __iter = iterateDraft,
        __len = measureDraft,
    }
    table.freeze(metatable)
    return { states = {}, metatable = metatable, created = 0 }
end

return createScope
