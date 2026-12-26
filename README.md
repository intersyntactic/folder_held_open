# is_folder_held_open

A folder held open by its descriptor, and files and folders opened, made,
renamed and removed by name inside it.

- `OpenFolder.at(folder)` opens the folder once, to read. Every call after
  works on that open folder, so a folder removed and remade under the same
  path meanwhile is not the one they reach: they fail instead.
- `FolderHeldOpen.passThrough(folder)` opens the folder to step through only,
  by its place in the tree (Linux `O_PATH`, macOS `O_SEARCH`): it needs just
  search permission on the folder, not read — for one like a root-owned
  `0711` mount this process passes through to its own entry but may not list.
  It resolves and reaches names beneath it like any held folder, but cannot
  set the folder's own mode or group. `OpenFolder` is a `FolderHeldOpen`
  opened to read, so it adds `setMode` and `setGroup`; `folderHere` and
  `folderBeneath` return an `OpenFolder`.
- `folderBeneath` and `fileBeneath` take a `RelativePath` and let the kernel
  resolve it: Linux's `openat2` with `RESOLVE_BENEATH | RESOLVE_NO_MAGICLINKS`,
  Darwin's `O_RESOLVE_BENEATH`. Links are followed while they stay beneath
  the folder; a `..` that climbs above it, a link that leads out, and every
  absolute link throw `LeavesTheFolder`.
- `fileHere`, `folderHere`, `createFileHere`, `makeFolderHere`, `renameHere`,
  `publishHere` (a rename that never replaces) and the removes take one
  `NameInFolder`: never empty, `.`, `..`, or with a `/`, NUL or lone
  surrogate. Opens of one name never follow a link.
- `OpenFile` reads, writes and flushes, sets its mode and group, and says
  what it is (`stat().kind`) and which file it is (`stat().identity`).

Errors are the ones `dart:io` throws: `PathNotFoundException` for a name
that isn't there, `FileSystemException` with the `OSError` otherwise.

Runs on Linux x64 and arm64 and on macOS. `kernelCallsKnownHere` is false
anywhere else, and every call throws `UnsupportedError`.

On Linux the first held folder opened in an isolate (by `OpenFolder.at` or
`FolderHeldOpen.passThrough`) calls `openat2` to confine itself, so a seccomp
`SystemCallFilter` that omits `openat2` makes every open fail closed, not only
the `beneath` calls.

```dart
final folder = OpenFolder.at(Directory('/run/fetched/suit-3'));
try {
  final staged = NameInFolder.staged(NameInFolder.parse('.fetch-')!);
  final file = folder.createFileHere(staged, 0x120); // 0440
  try {
    file.writeAll(bytes);
  } finally {
    file.close();
  }
  folder.renameHere(staged, NameInFolder.parse(sha256)!);
} finally {
  folder.close();
}
```
