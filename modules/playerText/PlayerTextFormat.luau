-- Constants of the player text module (requirement E11, design 25).
local PlayerTextTypes = require("./PlayerTextTypes")

local DEFAULT_CONTEXT: PlayerTextTypes.FilterContext = "PublicChat"

return table.freeze({
    -- The context of `FilterStringAsync` for text other players see when no other is given. Which
    -- context stored public text needs, and whether an author absent from the server is accepted,
    -- is what the conformance measurement `filterAbsentAuthor` settles on the real service
    -- (requirements, section 0); until it has, the context Roblox documents for public text.
    DEFAULT_CONTEXT = DEFAULT_CONTEXT,
    -- The longest text an entry may hold, in characters, when the game gives none.
    MAX_LENGTH = 200,
    -- How long a filtered text is kept: a change of the filter reaches a long-lived server after this.
    CACHE_SECONDS = 300,
    -- How many texts the cache of a server keeps, by author and text.
    MAX_ENTRIES = 1000,
    -- After a failure nothing is shown, and the filter is not asked again for that text before this.
    FAILURE_RETRY_SECONDS = 30,
    -- The viewer key of the text everyone may see.
    EVERYONE = "*",
    -- What `createPlayerText` raises with on a server with no TextService (a memory world).
    NO_FILTER = "createPlayerText: no TextService here: pass `filter`",
})
