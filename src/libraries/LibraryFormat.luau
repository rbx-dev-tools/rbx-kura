-- Constants of the libraries.

return {
    -- How a data store writes a buffer in the JSON it keeps: an object around the bytes in base64.
    -- The service may store the bytes compressed instead (a "zbase64" field), which is never
    -- larger, so a size counted with this form is an upper bound. Pinned by the conformance case
    -- `storesBuffers` on the real service.
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_JSON_SUFFIX = '"}',
}
