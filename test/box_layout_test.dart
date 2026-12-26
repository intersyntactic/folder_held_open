import 'dart:io';

import 'package:is_folder_held_open/is_folder_held_open.dart';
import 'package:test/test.dart';

/// The box's shape: a parent folder at `0711` owned by root, holding a child
/// at `2750` owned by the user running this. `tool/test_on_box_layout.dart`
/// lays it out as root and runs this as a created non-root user, passing the
/// paths in the environment.
///
/// root bypasses the mode, so the read-denial that is the whole point would
/// not happen as root and the test would pass without proving anything: the
/// first check here fails as root on purpose, so a root run is a failure, not
/// a false pass.
int _uid() {
  final out = Process.runSync('id', ['-u']).stdout;
  return out is String
      ? int.parse(out.trim())
      : throw StateError('id -u gave no text');
}

void main() {
  final parent = Platform.environment['BOX_PARENT'];
  final suitName = Platform.environment['BOX_SUIT_NAME'];
  // Skipped under a plain `dart test`: it needs the layout
  // tool/test_on_box_layout.dart makes as root and the paths it passes.
  final skipNoLayout = parent == null || suitName == null
      ? 'run via tool/test_on_box_layout.dart (sets BOX_PARENT, BOX_SUIT_NAME)'
      : null;
  final uid = _uid();

  test('a non-root user cannot list the 0711 root-owned parent', () {
    expect(uid, isNot(0), reason: 'run as a non-root user, not root');
    expect(Directory(parent!).listSync, throwsA(isA<FileSystemException>()));
  }, skip: skipNoLayout);

  test('OpenFolder.at fails on the parent, passThrough reaches the child', () {
    expect(
      () => OpenFolder.at(Directory(parent!)),
      throwsA(
        isA<FileSystemException>().having(
          (e) => e.osError?.errorCode,
          'errno',
          13, // EACCES
        ),
      ),
    );
    final held = FolderHeldOpen.passThrough(Directory(parent!));
    addTearDown(held.close);
    final child = held.folderHere(NameInFolder.parse(suitName!)!);
    addTearDown(child.close);
    // The child is 2750 and owned by this user, so it can be written.
    final staged = NameInFolder.staged(NameInFolder.parse('.t-')!);
    final file = child.createFileHere(staged, 0x180);
    file.writeAll('ok'.codeUnits);
    file.close();
    child.removeFileHere(staged);
  }, skip: skipNoLayout);
}
