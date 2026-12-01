-- Types of the examples of the user documentation: the code blocks of the pages are copies of
-- fixtures, which are analysed and run like any file of the repository.

-- What `syncPage` found on one page.
export type Synced = {
    -- The page with every marked block replaced by what its fixture shows.
    text: string,
    -- The fixtures the page shows, in order.
    shown: { string },
    -- A block with no example, a marker with no block, a fixture that does not exist.
    problems: { string },
}

return nil
