# ProfileStore, Scribe's patched copy

The baseline library of the bench. It is third-party code, kept exactly as published.

- **File**: `ProfileStore.luau`, copied byte for byte. Its git blob id is
  `c58ddbe9fd4028ae922b326531df7707c95cd256`, the same as in the source repository.
- **Origin**: https://github.com/ericplane/Scribe, commit
  `6bff41cf4d755f5fc77d3b558ea525d6ac345d7d` (2026-11-22), file
  `src/Internal/Store/ProfileStore.luau`.
- **What it is**: ProfileStore 1.0.3 by loleris (MAD STUDIO,
  https://github.com/MadStudioRoblox/ProfileStore), modified by Scribe. Every change is marked
  `SCRIBE PATCH` in the file: a save answers `"Saved" | "NotOwned" | "Failed"` instead of a boolean,
  `SaveAwait`, buffers copied instead of shared, an offline write by compare-and-set instead of a
  `SetAsync` that takes the record from a live session, a bounded save rotation, release requests
  deferred instead of dropped.
- **Licenses**: Apache-2.0 for ProfileStore (`LICENSE-Apache-2.0.txt`, the text Scribe ships with
  it); Scribe's changes under Scribe's MIT license (`LICENSE-Scribe-MIT.txt`).
- **Not modified here**: not reformatted, not renamed, not type-checked. The file starts with
  `--!nocheck`, and it is left out of formatting (`.styluaignore`) and of the strict analysis, so it
  stays comparable with the original and with a later release.
- **How the bench uses it**: without Scribe's own layer. The error classifier Scribe injects
  (`ProfileStore.ClassifyError`) stays nil, which keeps the original behaviour, and
  `ExternalShutdown` stays false, so the module closes its sessions itself in `BindToClose`.
  `bench/adapters/createProfileStoreAdapter.luau` loads the file once per simulated server.
