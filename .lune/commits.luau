-- Checks the message of every commit of a range against `committed.toml` (AGENTS.md: conventional
-- commits, lower case, imperative, 80 characters at most), merge commits included:
--
--   lune run commits                       the commits of HEAD that origin/main does not have
--   lune run commits -- <base> <head>      the commits of <head> that <base> does not have
--
-- A <base> that is missing, all zeros (the push that created a branch) or unknown to this clone
-- (the push that rewrote a branch) falls back to origin/main. Each message goes to `committed
-- --commit-file` on its own, so the run does not depend on committed opening the repository.
-- Needs `git` and `committed` on the path, and the whole history in the clone. Exits with 1 when
-- a message fails, 2 when the range cannot be read.
local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local FALLBACK_BASE = "origin/main"
-- An ignored folder: a message piped to committed's stdin through `process.exec` arrives empty
-- for about four commits in five ("Empty commits are disallowed", lune 0.10.4 on Windows).
local SCRATCH = ".scratch"
local MESSAGE_FILE = `{SCRATCH}/commit-message.txt`

local function git(arguments: { string }): (boolean, string)
    local result = process.exec("git", arguments)
    return result.ok, result.stdout
end

local function isCommit(revision: string): boolean
    local ok = git({ "cat-file", "-e", `{revision}^\{commit\}` })
    return ok
end

local positional: { string } = {}
for _, argument in process.args do
    if argument ~= "--" then
        table.insert(positional, argument)
    end
end

local head = positional[2] or "HEAD"
if not isCommit(head) then
    stdio.ewrite(`no commit {head} in this clone\n`)
    process.exit(2)
end

local base = positional[1]
if base == nil or string.match(base, "^0+$") ~= nil or not isCommit(base) then
    if base ~= nil then
        stdio.write(`base {base} is not a commit of this clone: checking from {FALLBACK_BASE}\n`)
    end
    base = FALLBACK_BASE
end
if not isCommit(base) then
    stdio.ewrite(`no commit {base} in this clone: fetch the whole history\n`)
    process.exit(2)
end

local listed, list = git({ "rev-list", "--reverse", `{base}..{head}` })
if not listed then
    stdio.ewrite(`git rev-list {base}..{head} failed\n`)
    process.exit(2)
end

if not fs.isDir(SCRATCH) then
    fs.writeDir(SCRATCH)
end
local checked = 0
local failed = 0
for sha in string.gmatch(list, "%x+") do
    local read, message = git({ "log", "-1", "--format=%B", sha })
    if not read then
        stdio.ewrite(`cannot read the message of {sha}\n`)
        process.exit(2)
    end
    fs.writeFile(MESSAGE_FILE, message)
    local result = process.exec("committed", { "--config", "committed.toml", "--commit-file", MESSAGE_FILE })
    checked += 1
    local subject = string.match(message, "^[^\n]*") or ""
    if result.ok then
        stdio.write(`ok    {string.sub(sha, 1, 7)} {subject}\n`)
    else
        failed += 1
        stdio.write(`FAIL  {string.sub(sha, 1, 7)} {subject}\n`)
        stdio.write(result.stdout)
        stdio.write(result.stderr)
    end
end

if fs.isFile(MESSAGE_FILE) then
    fs.removeFile(MESSAGE_FILE)
end
stdio.write(`{checked} commits of {base}..{head} checked, {failed} failed\n`)
process.exit(if failed > 0 then 1 else 0)
