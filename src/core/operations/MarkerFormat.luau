-- Constants of the markers of a record (requirement A26, design 31.7).

return table.freeze({
    -- The zone of the record that keeps them, and the plug-in of the core that owns it. It is
    -- registered by the first operation that declares a marker, so a game that uses none keeps
    -- the name free for a slice.
    ZONE = "markers",
    PLUGIN_NAME = "markers",
    -- The longest name a marker may have: every marker stays in the record for good.
    MAX_NAME_LENGTH = 100,
    -- The most markers one record keeps (tunable C1). A marker is never forgotten, so the zone is
    -- bounded by refusing a new one past this count ("TooMany", its `detail` the name): the grant
    -- is refused with it, never given unmarked. A game names its markers in its code (a starter
    -- pack, a code, a season), far fewer than this; 200 names of 100 characters are 22 KB.
    MAX_MARKERS = 200,
})
