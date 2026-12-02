-- The name of the switch of a pair of versions of a slice (requirement S3, design 30.5):
-- `schema.inventory.serializer0.v3`. A tool turns it on once every server of the universe runs the
-- build whose newest pair it is; with `rollout = "twoStep"` a save writes the newest pair whose
-- switch is on (`writePair`).
local SliceFormat = require("./SliceFormat")

local function pairSwitch(key: string, serializer: number, version: number): string
    return `{SliceFormat.PAIR_SWITCH_PREFIX}.{key}.serializer{serializer}.v{version}`
end

return pairSwitch
