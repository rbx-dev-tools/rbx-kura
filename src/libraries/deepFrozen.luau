-- The tables `deepFreeze` froze whole: a table is here only once it and every table inside it are
-- frozen, so nothing in it can change any more (design 9.1, 19.4). A cache that keeps what it
-- learned about a table (a total per item, a size, a check passed) keys on this set, never on
-- `table.isfrozen`: `table.freeze` is shallow, and a table a game froze itself can hold a table
-- that still changes. Weak keys: a table nothing else holds is forgotten.
local LibraryFormat = require("./LibraryFormat")

local deepFrozen: { [unknown]: boolean } = {}
setmetatable(deepFrozen, LibraryFormat.WEAK_KEYS)

return deepFrozen
