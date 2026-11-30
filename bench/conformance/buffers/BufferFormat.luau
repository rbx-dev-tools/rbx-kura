-- Constants of the measures of the conformance case `storesBuffers` (docs/values.md).
return table.freeze({
    -- The contents measured: all zeros, a short text repeated, records of a game packed in binary,
    -- and the output of a strong pseudo-random generator (incompressible).
    KINDS = table.freeze({ "zeros", "repetitive", "packed", "random" }),
    -- The sizes measured for each content, in bytes.
    SIZES = table.freeze({ 0, 1, 1024, 102400, 1048576, 3145728 }),
    -- Above this size, a buffer is only compared with the levels that matched a smaller one: a
    -- high zstd level on megabytes takes seconds.
    ALL_LEVELS_MAX_BYTES = 1048576,
    -- Every size from 0 to this one is encoded once per content, to see where the form changes.
    SWEEP_MAX_BYTES = 200,
    -- Real seconds each part may take before what is left of it is skipped (a case has 120).
    FORMS_SECONDS = 40,
    LIMIT_SECONDS = 45,
    -- While the service accepts incompressible buffers past the limit, the next one is this much
    -- larger, then this many times more each time.
    FIRST_STEP_BYTES = 8,
    STEP_GROWTH = 8,
    -- Writes the search of the limit may make.
    LIMIT_WRITES = 16,
    -- The largest buffer the search makes, as a multiple of the limit.
    MAX_RAW_FACTOR = 4,
    -- One record of the packed content, in bytes.
    PACKED_RECORD_BYTES = 17,
    REPEATED_TEXT = "item:sword;level:12;",
})
