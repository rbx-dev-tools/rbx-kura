-- Types of the player text module (requirement E11, design 25): text a player wrote is stored raw
-- with its author, and shown to others only through the filter of the moment, at display.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

-- What a slice stores: the raw text and the user id of its author. Never filtered text: the filter
-- changes, and a stored result would be wrong for ever.
export type Entry = { text: string, author: number }

-- The `Enum.TextFilterContext` a text is filtered with, by name.
export type FilterContext = "PublicChat" | "PrivateChat"

-- What `TextService:FilterStringAsync` returns, as the module uses it. Both calls yield, and raise
-- when the service fails.
export type FilteredText = {
    -- `GetNonChatStringForBroadcastAsync`: the text as every player may see it.
    broadcast: () -> string,
    -- `GetNonChatStringForUserAsync`: the text as that viewer may see it.
    forUser: (viewer: number) -> string,
}

-- The filter port: `TextService:FilterStringAsync(text, author, context)`. Yields, and raises when
-- the service fails or refuses the author.
export type TextFilter = {
    filter: (text: string, author: number, context: FilterContext) -> FilteredText,
}

export type Config = {
    -- The service that filters: `createRobloxTextFilter` in a game, a fake in tests.
    filter: TextFilter,
    -- The context text is filtered in (PlayerTextFormat.DEFAULT_CONTEXT when absent).
    context: FilterContext?,
    -- The longest text an entry may hold, in characters.
    maxLength: number?,
    -- How long a filtered text is kept, so a change of the filter reaches long-lived servers.
    cacheSeconds: number?,
    -- How many texts the cache keeps, by author and text; the oldest goes first.
    maxEntries: number?,
}

-- Why `entry` refuses a text: not a string of valid UTF-8, or an author that is not a user id
-- ("Invalid"); longer than `maxLength` ("TooLarge").
export type EntryRefusal = "Invalid" | "TooLarge"

-- What the filter answered for one text of one author, and the strings shown from it, by viewer
-- ("*" for everyone).
export type Filtered = {
    -- `clock()` when the filter answered or failed.
    at: number,
    -- Nil when `FilterStringAsync` failed: nothing is shown until `FAILURE_RETRY_SECONDS` passed.
    result: FilteredText?,
    shown: { [string]: string },
    -- When the call for a viewer failed, by viewer.
    refused: { [string]: number },
}

-- What a call for one viewer gave: nil after a failure. A table, so a gate carries it under both
-- solvers.
export type Shown = { text: string? }

export type State = {
    filter: TextFilter,
    context: FilterContext,
    maxLength: number,
    cacheSeconds: number,
    maxEntries: number,
    clock: () -> number,
    spawn: (fn: () -> ()) -> (),
    -- Wakes the threads waiting on a filter that is running (the tasks port, E12).
    resume: LibraryTypes.Resume,
    report: {
        warn: (message: string) -> (),
        fail: (message: string) -> (),
        count: (name: string, amount: number) -> (),
    },
    -- By author and text.
    cache: { [string]: Filtered },
    -- The keys of `cache`, oldest first.
    order: { string },
    -- The filters and the calls per viewer that are running, so each runs once.
    filtering: { [string]: LibraryTypes.Gate<Filtered> },
    showing: { [string]: LibraryTypes.Gate<Shown> },
}

-- What the cache of a server knows of a text for one viewer: the string to show, a failure too
-- recent to ask the filter again, or nothing yet.
export type Known = "shown" | "failed" | "missing"

export type PlayerText = {
    -- The entry to store for a text a player wrote, checked for valid UTF-8 and length. Never
    -- yields.
    entry: (text: string, author: number) -> PlayerDataTypes.Result<Entry>,
    -- Whether a value is an entry: for the `validate` of a slice that stores them.
    isEntry: (value: unknown) -> boolean,
    -- The text as `viewer` may see it, or as everyone may when `viewer` is nil. Nil while the
    -- filter runs and after it failed: the caller then shows nothing, never the raw text. Never
    -- yields: the first call starts the filter, a later call finds its result.
    show: (entry: Entry, viewer: number?) -> string?,
    -- The same, waiting for the filter. Yields.
    showAsync: (entry: Entry, viewer: number?) -> string?,
}

return nil
