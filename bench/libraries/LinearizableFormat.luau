-- Constants of the linearizability checker (`checkLinearizable`).

return {
    -- Steps one search may take before it answers `undecided`. A history of the shared scenarios
    -- (about 400 operations on one object) takes a few thousand when it is linearizable.
    SEARCH_STEPS = 2000000,
    -- Steps the narrowing of a conflict may spend over all its searches, and one of its searches.
    SHRINK_STEPS = 2000000,
    SHRINK_SEARCH_STEPS = 50000,
    -- States kept per operation in which its answer was refused, for the reader.
    TRIED_KEPT = 4,
    -- Columns of the bars of the timeline, and how many operations that overlap the one no order
    -- could place it shows beside the answers in conflict.
    TIMELINE_WIDTH = 40,
    TIMELINE_ALONGSIDE = 8,
}
