# Changelog

## 0.1.1

- A closed `OpenFile` or `OpenFolder` throws `StateError` on any use, a
  second `close` included, rather than pass its old descriptor number to
  the kernel, which may have given it to another file.
- The kernel's confinement is tried once before anything else: a system
  whose kernel opens `..` beneath a folder (a macOS older than
  `O_RESOLVE_BENEATH`) is unsupported, and `kernelCallsKnownHere` is false.
- The first failed call in an isolate reports its own errno: errno's lookup
  is made before any call.
- `whereBeneath` says `NotBeneath` for a file removed since it was opened
  (Linux names it with " (deleted)" after its old name), finds files
  beneath a folder held at `/`, and says `UnderANameNoPathHolds` rather
  than throw when the folder's own path is not UTF-8.
- CI runs the tests on Linux arm64 as well as x64.

## 0.1.0

- `OpenFolder`, `OpenFile`, `NameInFolder` and the kernel calls beneath
  them, moved from is_file_driver 0.15.0's `lib/src/kernel_files.dart`.
  `NameInFolder.staged` takes the prefix of the name it makes.
