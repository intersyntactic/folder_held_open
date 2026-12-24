import 'dart:io';

import 'package:is_folder_held_open/is_folder_held_open.dart';
import 'package:test/test.dart';

/// Alone in its file, so this isolate's first failed call is the one here.
void main() {
  test('the first failure in an isolate reports its own errno', () {
    final base = Directory.systemTemp.createTempSync('first_failure_');
    addTearDown(() => base.deleteSync(recursive: true));
    final folder = OpenFolder.at(base);
    addTearDown(folder.close);
    expect(
      () => folder.fileHere(NameInFolder.parse('gone')!, forWriting: false),
      throwsA(isA<PathNotFoundException>()),
    );
  });
}
