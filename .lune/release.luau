-- One version for the 14 packages (CONTRIBUTING.md, "Releasing").
--
--   lune run release -- 0.1.1                 sets the version in every pesde.toml and pesde.lock
--                                             and in the README, dates the changelog, and prints
--                                             the git commands (it commits, tags, pushes nothing);
--                                             refuses a public name removed or renamed since the
--                                             last tag unless the major version goes up, and
--                                             copies bench/golden/records under the version
--   lune run release -- --check               exits with 1 when the manifests differ
--   lune run release -- --check --tag v0.1.1  also when the tag is not the version
local ApiFormat = require("../bench/api/ApiFormat")
local GoldenFormat = require("../bench/golden/GoldenFormat")
local buildApi = require("../bench/api/buildApi")
local checkApiChange = require("../bench/release/checkApiChange")
local checkVersions = require("../bench/release/checkVersions")
local datetime = require("@lune/datetime")
local fs = require("@lune/fs")
local isNewer = require("../bench/release/isNewer")
local listManifests = require("../bench/release/listManifests")
local process = require("@lune/process")
local readVersion = require("../bench/release/readVersion")
local releaseChangelog = require("../bench/release/releaseChangelog")
local renderApi = require("../bench/api/renderApi")
local setVersion = require("../bench/release/setVersion")

local function fail(message: string): never
    print(message)
    return process.exit(1)
end

-- Lune may hand the `--` of the command line over: it says nothing here.
local args = table.clone(process.args)
if args[1] == "--" then
    table.remove(args, 1)
end

local function check()
    local tag = if args[2] == "--tag" then args[3] else nil
    if args[2] ~= nil and tag == nil then
        fail("usage: lune run release -- --check [--tag <tag>]")
    end
    local manifests = listManifests(".")
    local problems = checkVersions(manifests, tag)
    if #problems > 0 then
        fail(table.concat(problems, "\n"))
    end
    print(`{#manifests} manifests at one version`)
end

local function release(version: string?)
    local current = readVersion(fs.readFile("src/pesde.toml"))
    if version == nil or current == nil or not isNewer(version, current) then
        fail(`usage: lune run release -- <version newer than {current or "?"}>`)
        return
    end
    local date = datetime.now():formatUniversalTime("%Y-%m-%d")
    -- Decided before the first write: a refusal leaves the repository as it was.
    -- The public API against the snapshot of the last release (CONTRIBUTING.md, "The public API").
    local shown = process.exec("git", { "show", `v{current}:{ApiFormat.SNAPSHOT}` })
    local apiProblem = checkApiChange(
        if shown.ok then shown.stdout else nil,
        if fs.isFile(ApiFormat.SNAPSHOT) then fs.readFile(ApiFormat.SNAPSHOT) else "",
        renderApi(buildApi()),
        current,
        version
    )
    if apiProblem ~= nil then
        fail(apiProblem)
        return
    end
    local changelog = releaseChangelog(fs.readFile("CHANGELOG.md"), version, date)
    if changelog == nil then
        fail(`CHANGELOG.md has no unreleased section, or already has {version}`)
        return
    end
    fs.writeFile("CHANGELOG.md", changelog)
    local changed = { "CHANGELOG.md", "README.md" }
    for _, manifest in listManifests(".") do
        for _, file in { "pesde.toml", "pesde.lock" } do
            local path = if manifest.folder == "." then file else `{manifest.folder}/{file}`
            if fs.isFile(path) then
                fs.writeFile(path, setVersion(fs.readFile(path), current, version))
                table.insert(changed, path)
            end
        end
    end
    -- The golden records of this version stay under it, loaded by every later build (A35).
    local golden = `{GoldenFormat.ROOT}/v{version}`
    if fs.isDir(GoldenFormat.RECORDS) and not fs.isDir(golden) then
        fs.writeDir(golden)
        for _, file in fs.readDir(GoldenFormat.RECORDS) do
            fs.copy(`{GoldenFormat.RECORDS}/{file}`, `{golden}/{file}`)
        end
        table.insert(changed, golden)
    end
    local readme = string.gsub(fs.readFile("README.md"), "%*%*Version %d+%.%d+%.%d+", `**Version {version}`)
    fs.writeFile("README.md", readme)
    print(`version {current} -> {version}. Check the diff, then:`)
    print(`  git add {table.concat(changed, " ")}`)
    print(`  git commit -m "chore(release): release {version}"`)
    print(`  git tag v{version}`)
    print(`  git push origin HEAD v{version}`)
end

if args[1] == "--check" then
    check()
else
    release(args[1])
end
