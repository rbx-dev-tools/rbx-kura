-- The pure parts of `lune run release`, and the one version of the manifests of the repository.
local ReleaseTypes = require("./ReleaseTypes")
local SpecTypes = require("../spec/SpecTypes")
local checkVersions = require("./checkVersions")
local isNewer = require("./isNewer")
local listManifests = require("./listManifests")
local readVersion = require("./readVersion")
local releaseChangelog = require("./releaseChangelog")
local setVersion = require("./setVersion")

return function(spec: SpecTypes.Spec)
    spec.test("a version is newer by its numbers, never by its text", function(expect)
        expect.truthy(isNewer("0.1.10", "0.1.9"))
        expect.truthy(isNewer("1.0.0", "0.9.9"))
        expect.equal(isNewer("0.1.0", "0.1.0"), false)
        expect.equal(isNewer("0.0.9", "0.1.0"), false)
        expect.equal(isNewer("v0.2.0", "0.1.0"), false)
        expect.equal(isNewer("0.2", "0.1.0"), false)
    end)

    spec.test("a manifest and a lock file take the new version", function(expect)
        local lock = 'format = 2\nversion = "0.1.0"\n[graph."kura/kura@0.1.0 roblox"]\n'
            .. 'Kura = ["kura/kura@0.1.0 roblox"]\nother = "a/b@0.1.0"\n'
        local set = setVersion(lock, "0.1.0", "0.2.0")
        expect.equal(readVersion(set), "0.2.0")
        expect.equal(
            set,
            'format = 2\nversion = "0.2.0"\n[graph."kura/kura@0.2.0 roblox"]\n'
                .. 'Kura = ["kura/kura@0.2.0 roblox"]\nother = "a/b@0.1.0"\n'
        )
        expect.equal(setVersion('version = "0.1.0"\n', "0.1.0", "0.1.1"), 'version = "0.1.1"\n')
    end)

    spec.test("the changelog dates the unreleased section and opens a new one", function(expect)
        local text = "# Changelog\n\n## 0.1.x (unreleased)\n\n- a\n"
        expect.equal(
            releaseChangelog(text, "0.1.1", "2026-12-02"),
            "# Changelog\n\n## 0.1.x (unreleased)\n\n## 0.1.1 (2026-12-02)\n\n- a\n"
        )
        expect.equal(releaseChangelog("# Changelog\n\n## 0.1.0 (2026-12-02)\n", "0.1.1", "2026-12-02"), nil)
        expect.equal(releaseChangelog(text .. "\n## 0.1.1 (2026-12-01)\n", "0.1.1", "2026-12-02"), nil)
    end)

    spec.test("a manifest at another version and a wrong tag are told", function(expect)
        local manifests: { ReleaseTypes.Manifest } =
            { { folder = "src", version = "0.1.1" }, { folder = "modules/a", version = "0.1.0" } }
        expect.equal(#checkVersions(manifests, "v0.1.1"), 1)
        expect.equal(#checkVersions({ manifests[1] }, "v0.1.1"), 0)
        expect.equal(#checkVersions({ manifests[1] }, "v0.1.0"), 1)
    end)

    spec.test("every manifest of the repository has the version of the core", function(expect)
        local manifests = listManifests(".")
        expect.equal(#manifests, 14)
        expect.equal(checkVersions(manifests, nil), {})
    end)
end
