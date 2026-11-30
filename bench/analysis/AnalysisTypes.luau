-- Types of the analysis helpers: what `lune run analyze` checks beyond the sources themselves.

-- A copy of a fixture that lacks one case of a match, and must fail the analysis.
export type Variant = { case: string, source: string }

return nil
