import 'dart:io';

import 'package:is_folder_held_open/is_folder_held_open.dart';
import 'package:test/test.dart';

/// Alone in its file, so the pass-through open here is this isolate's first
/// held folder: it must run the confinement probe (a `..` opened beneath it)
/// with its own descriptor as the folder, which on Linux is an `O_PATH`
/// descriptor and on macOS an `O_SEARCH` one. If either could not serve as
/// the probe's folder, this open would throw instead of confining.
void main() {
  test('passThrough as the first held folder runs the confinement probe '
      'and resolves names beneath it', () {
    final base = Directory.systemTemp.createTempSync('pass_through_first_');
    addTearDown(() => base.deleteSync(recursive: true));
    File('${base.path}/doc.txt').writeAsStringSync('inside');

    final held = FolderHeldOpen.passThrough(base);
    addTearDown(held.close);

    final file = held.fileHere(
      NameInFolder.parse('doc.txt')!,
      forWriting: false,
    );
    addTearDown(file.close);
    expect(String.fromCharCodes(file.readUpTo(1 << 16)), 'inside');
  });
}
