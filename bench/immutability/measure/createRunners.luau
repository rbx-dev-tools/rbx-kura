-- The options as runners: each turns the old (frozen) value into the new one for one operation,
-- and freezes what is new, as the library would before handing it out.
--
--   A           manual clones, frozen everywhere (production included)
--   A-nofreeze  the same without the freeze, what production does today
--   B           deep copy, change in place, restore sharing by position, freeze
--   B-origin    deep copy that remembers origins, change in place, restore sharing by origin, freeze
--   B-noshare   deep copy, change in place, freeze: every table is new
--   C           copy-on-write draft, freeze
local ImmutTypes = require("../ImmutTypes")
local copyWithOrigins = require("./copyWithOrigins")
local deepCopy = require("../../../src/libraries/deepCopy")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local produce = require("../draft/produce")
local restoreByOrigin = require("./restoreByOrigin")
local restoreSharing = require("./restoreSharing")

export type OptionRunners<T> = { [string]: ImmutTypes.Runner<T> }

local function createRunners<T>(
    manual: ImmutTypes.Run<T>,
    mutate: ImmutTypes.Mutate<T>,
    onDraft: ImmutTypes.Mutate<T>
): OptionRunners<T>
    return {
        ["A"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local new = manual(old, targets)
            deepFreeze(new)
            return new
        end,
        ["A-nofreeze"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            return manual(old, targets)
        end,
        ["B"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local copy = deepCopy(old) :: T -- a deep copy of a T is a T
            mutate(copy, targets)
            local new = restoreSharing(old, copy) :: T -- either old or copy
            deepFreeze(new)
            return new
        end,
        ["B-origin"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local origins: { [unknown]: unknown } = {}
            local copy = copyWithOrigins(old, origins) :: T -- a deep copy of a T is a T
            mutate(copy, targets)
            local new = restoreByOrigin(copy, origins) :: T -- either old or copy
            deepFreeze(new)
            return new
        end,
        ["B-noshare"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local copy = deepCopy(old) :: T
            mutate(copy, targets)
            deepFreeze(copy)
            return copy
        end,
        ["C"] = function(old: T, targets: ImmutTypes.Targets, stats: ImmutTypes.Stats): T
            local new = produce(old, function(draft: T): T?
                onDraft(draft, targets)
                return nil
            end, stats)
            deepFreeze(new)
            return new
        end,
    }
end

return createRunners
