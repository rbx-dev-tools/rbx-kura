-- Types of the measures of the conformance case `storesBuffers`.

-- How HttpService:JSONEncode wrote one buffer.
export type Form = {
    -- "base64" or "zbase64"; nil when the text is not the expected object around a payload.
    key: string?,
    payload: string,
    -- The length of the whole text.
    length: number,
}

-- The levels of EncodingService whose zstd frame is the one HttpService wrote, byte for byte, and
-- those whose blocks are the same under another header.
export type LevelMatch = { exact: { number }, sameBlocks: { number }, refused: { number } }

-- One write of the search of the size limit.
export type Attempt = { kind: string, bytes: number, json: number, accepted: boolean, error: string? }

return nil
