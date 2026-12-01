-- Types of the completion harness (requirement A16): what a fixture marks, what luau-lsp answers at
-- each mark, and what a case expects of it, under each type solver.

export type Solver = "old" | "new"

-- A zero-based position, as the language server protocol counts it.
export type Position = { line: number, character: number }

-- A mark in a fixture. `complete`: `--[[@name]]word` asks for completion at the mark, with `word`
-- (and its `= value,` when it starts a field) taken out, as a developer has it while typing.
-- `variant`: `--[[@name=text]]` replaces the rest of its line with `text`, and the diagnostics of
-- that version of the file are checked.
export type Marker = {
    name: string,
    kind: "complete" | "variant",
    position: Position,
    -- Where the type of the value being completed is asked: the end of the name before the dot.
    hover: Position?,
}

-- One version of a fixture's text, and the position of the mark it was made for.
export type Placed = { text: string, position: Position }

export type Diagnostic = { line: number, message: string, severity: number }

-- What luau-lsp answered for one mark under one solver.
export type Answer = {
    marker: string,
    -- The labels of the completion items, sorted, keywords left out.
    items: { string },
    hover: string?,
    -- For a variant: the diagnostics of that version of the file.
    diagnostics: { Diagnostic },
}

-- What one fixture gave under one solver.
export type FixtureAnswer = {
    fixture: string,
    solver: Solver,
    -- The diagnostics of the fixture as it is on disk: none is expected.
    clean: { Diagnostic },
    answers: { [string]: Answer },
}

-- What a mark must give. `items` must all be offered; with `exact`, nothing else. `hover` is a
-- piece of text the hover must hold. `error` is a piece of text an error of the variant must
-- hold; `noError` says the variant must analyse clean. `new` and `old` override this for one
-- solver, for a gap of that solver alone.
export type Expectation = {
    items: { string }?,
    exact: boolean?,
    hover: string?,
    error: string?,
    noError: boolean?,
}

export type Case = {
    marker: string,
    -- What a developer expects there, in words, for the report.
    what: string,
    expect: Expectation,
    old: Expectation?,
    new: Expectation?,
    -- A variant applied in the same version of the file as this completion mark.
    with: string?,
}

export type Fixture = { path: string, cases: { Case } }

-- A message of the language server protocol, decoded from JSON: its shape is checked where it
-- is read.
export type Message = { [string]: unknown }

export type Client = {
    request: (method: string, params: unknown) -> unknown,
    notify: (method: string, params: unknown) -> (),
    close: (graceful: boolean) -> (),
}

return nil
