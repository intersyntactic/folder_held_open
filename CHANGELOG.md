# Changelog

## 0.2.0

- `FolderHeldOpen.passThrough` holds a folder open by its place in the tree
  (Linux `O_PATH`, macOS `O_SEARCH`), which needs only search permission on
  the folder, not read — for a folder like a root-owned `0711` mount this
  process steps through to its own entry but may not list. Names are resolved
  and reached beneath it as from any held folder, but its own mode and group
  cannot be set through it. `OpenFolder` is now a `FolderHeldOpen` that was
  opened to read (`OpenFolder.at`), adding `setMode` and `setGroup`;
  `folderHere` and `folderBeneath` still return an `OpenFolder`.

## 0.1.1

- A closed `OpenFile` or `OpenFolder` throws `StateError` on any use, a
  second `close` included, rather than pass its old descriptor number to
  the kernel, which may have given it to another file.
- The first `OpenFolder.at` in an isolate tries the kernel's confinement on
  the folder it opened: if the kernel opens `..` beneath it (a macOS older
  than `O_RESOLVE_BENEATH`), it throws `UnsupportedError`; if the check
  fails another way (no descriptors left, no `openat2`), the
  `FileSystemException` says why.
- The first failed call in an isolate reports its own errno: errno's lookup
  is made before any call.
- `whereBeneath` answers `Beneath` only when the kernel's name for the open
  still opens, beneath the folder, to the same file: a removal, a rename or
  a hard link since can leave that name stale (Linux puts " (deleted)"
  after a removed one). On macOS, which has no `O_PATH`, a file the
  process cannot read is `NotBeneath` too. It finds files beneath a folder held at `/`, and
  says `UnderANameNoPathHolds` rather than throw when the folder's own path
  is not UTF-8.
- CI runs the tests on Linux arm64 as well as x64.

## 0.1.0

- `OpenFolder`, `OpenFile`, `NameInFolder` and the kernel calls beneath
  them, moved from is_file_driver 0.15.0's `lib/src/kernel_files.dart`.
  `NameInFolder.staged` takes the prefix of the name it makes.
