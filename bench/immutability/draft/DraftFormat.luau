-- Constants of the draft of option C.
local DraftFormat = {}

-- The private key under which a draft holds its state.
DraftFormat.STATE = table.freeze({ "draft state" })

DraftFormat.MISUSE = "a draft was read raw (pairs, next, ipairs or a table function): "
    .. "iterate with `for k, v in draft` and use the draft's insert and remove"
DraftFormat.REVOKED = "a draft was used after its operation ended"
DraftFormat.CLONED = "a draft was copied with table.clone: build the new table field by field"
DraftFormat.RETURNED = "an operation on a draft must change the draft or return a new value, not both"

return DraftFormat
