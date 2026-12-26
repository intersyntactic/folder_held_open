import 'dart:io';

import 'package:is_folder_held_open/is_folder_held_open.dart';
import 'package:test/test.dart';

NameInFolder name(String raw) => NameInFolder.parse(raw)!;

int _uid() {
  final out = Process.runSync('id', ['-u']).stdout;
  return out is String
      ? int.parse(out.trim())
      : throw StateError('id -u gave no text');
}

/// A folder mode `0311` gives its owner search and write but not read, the
/// shape of a pass-through mount: this process may step through to its own
/// entry but may not list the folder. root bypasses the mode, so these only
/// tell search-only from readable as a non-root user — which is how a
/// Docker-as-root run misses them.
void main() {
  final uid = _uid();
  final skipAsRoot = uid == 0
      ? 'root bypasses the folder mode, so a search-only folder cannot be '
            'told from a readable one; run as a non-root user'
      : null;

  late Directory base;
  late Directory parent;

  setUp(() {
    base = Directory.systemTemp.createTempSync('pass_through_');
    parent = Directory('${base.path}/parent')..createSync();
    Directory('${parent.path}/suit').createSync();
    File('${parent.path}/suit/doc.txt').writeAsStringSync('inside');
    // Search and write for the owner, no read: traversable, not listable.
    expect(Process.runSync('chmod', ['0311', parent.path]).exitCode, 0);
  });

  tearDown(() {
    // Readable again so the recursive delete can walk it.
    Process.runSync('chmod', ['0700', parent.path]);
    base.deleteSync(recursive: true);
  });

  test('OpenFolder.at needs read, so it fails on a search-only folder', () {
    expect(
      () => OpenFolder.at(parent),
      throwsA(
        isA<FileSystemException>().having(
          (e) => e.osError?.errorCode,
          'errno',
          13, // EACCES
        ),
      ),
    );
  }, skip: skipAsRoot);

  test('passThrough steps through to a child the owner can read', () {
    final held = FolderHeldOpen.passThrough(parent);
    addTearDown(held.close);
    final suit = held.folderHere(name('suit'));
    addTearDown(suit.close);
    final file = suit.fileHere(name('doc.txt'), forWriting: false);
    addTearDown(file.close);
    expect(String.fromCharCodes(file.readUpTo(1 << 16)), 'inside');
  }, skip: skipAsRoot);

  test('passThrough can make and remove a name in a search-only folder', () {
    final held = FolderHeldOpen.passThrough(parent);
    addTearDown(held.close);
    final staged = NameInFolder.staged(name('.t-'));
    final file = held.createFileHere(staged, 0x180);
    file.writeAll('hi'.codeUnits);
    file.close();
    held.renameHere(staged, name('landed'));
    held.removeFileHere(name('landed'));
  }, skip: skipAsRoot);
}
