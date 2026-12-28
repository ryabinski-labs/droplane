# Changelog

All notable changes are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.2.0] - 2026-12-28

### Security

- Added a mutation fuzzer for the parsers that read phone filenames and thumbnail bytes; CI runs it weekly and on TransferCore changes.

### Added

- A Show menu in the phone list: All, Videos, Photos, Horizontal videos, and Vertical videos. Orientation modes hide every other file and keep subfolders visible.
- Copy All Shown copies exactly the videos the filter is showing and never a hidden row.
- A Copied column marks phone files that Droplane copied to the Mac during the current session; previewing a file does not mark it.
- An Orientation column reads Vertical, Horizontal, or Square from the phone's sample or thumbnail, with a checking strip and a count of files the phone could not describe.
- Command-1 through Command-5 switch the Show mode from the View menu.

### Fixed

- Droplane no longer gets stuck on "Another app is using your phone" when macOS's camera import service (`ptpcamerad`) has taken the phone, for example after Preview opens. Droplane stops the service and connects. If Photos or Image Capture is open, it asks first.
- When another app has the phone, the message names it, and Droplane connects by itself once that app quits.
- Waiting for a busy phone no longer leaks a USB connection every two seconds.
- Portrait videos encoded as landscape frames with a rotation matrix now show Vertical instead of Horizontal. Droplane reads the MP4 `tkhd` matrix from a small head or tail fetch and falls back to the thumbnail.

## [0.1.2] - 2026-11-03

### Added

- A custom Beam app icon, built from a vector source with a reproducible `.icns` pipeline.

## [0.1.1] - 2026-11-03

First signed and notarized release. Apple Silicon only.

### Added

- Developer ID signed, notarized, stapled DMG; macOS opens it without the unidentified-developer warning.
- Release checksums, SHA-256 verification, and SLSA provenance for the DMG.
- The copy bar now shows the current file and the overall queue total as separate lines.
- The toolbar ring and VoiceOver use the same overall fraction.

### Fixed

- Finished files stay in the copy total until the queue is empty, so the bar no longer resets to the next file.
- The copy bar's bar and byte text now use the same total.

## [0.1.0] - 2026-10-30

First pre-release. Ad-hoc signed, Apple Silicon only; not yet notarized.

### Added

- Shortcut to the phone's `Movies/PrimeCam` folder, shown first with PrimeCam's mark when it exists.
- Copy progress bar at the bottom of the browser window, with the current file, bytes copied, and Stop.
- Clicking the Dock icon with no window open now opens one.
- `-DemoOnly YES` launch option that opens the Demo Phone without touching USB.
- Finder-style browser for an Android phone over MTP, with sidebar, sortable list, and path bar.
- Drag files from the phone to Finder and from Finder to the phone.
- Transfer queue with progress, Stop, and Retry.
- Conflict prompts (Replace or Merge, Keep Both, Skip) with Apply to All.
- Rename, new folder, and delete on the phone.
- Demo Phone for trying the app without a device.

[Unreleased]: https://github.com/ryabinski-labs/droplane/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/ryabinski-labs/droplane/releases/tag/v0.2.0
[0.1.2]: https://github.com/ryabinski-labs/droplane/releases/tag/v0.1.2
[0.1.1]: https://github.com/ryabinski-labs/droplane/releases/tag/v0.1.1
[0.1.0]: https://github.com/ryabinski-labs/droplane/releases/tag/v0.1.0
