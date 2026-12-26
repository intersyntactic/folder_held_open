import 'dart:io';

/// Lays out the box's shape as root and runs `test/box_layout_test.dart` as a
/// created non-root user: a parent folder at `0711` owned by root, holding a
/// child at `2750` owned by the user. Docker runs as root by default, and
/// root bypasses the folder mode, so the pass-through bug shows only to a
/// non-root user — this makes one and runs the test as it.
///
/// It resolves (`dart pub get`) and runs the package as that user, so the pub
/// cache and the `.dart_tool` it writes are ones the user can read; a
/// root-written cache under `/root` would not be. Run inside a Linux
/// container from the package root, as root (or under `sudo`):
///   dart tool/test_on_box_layout.dart
void main() {
  if (_uid() != 0) {
    stderr.writeln(
      'run me as root (e.g. in a Docker container or under sudo): I make a '
      'root-owned 0711 folder and a user that reads beneath it',
    );
    exit(2);
  }
  const user = 'boxtester';
  // Tolerated if the user is already there from an earlier run.
  Process.runSync('useradd', ['-m', user]);

  final base = Directory.systemTemp.createTempSync('box_layout_');
  final parent = Directory('${base.path}/fetched')..createSync();
  final suit = Directory('${parent.path}/suit')..createSync();
  File('${suit.path}/doc.txt').writeAsStringSync('inside');

  // The child: owned by the user, setgid, group-readable (2750).
  _must('chown', ['-R', '$user:$user', suit.path]);
  _must('chmod', ['2750', suit.path]);
  // The parent: root-owned, pass-through only (0711). The temp dirs above it
  // must let the user step through to reach it.
  _must('chmod', ['0711', base.path]);
  _must('chown', ['root:root', parent.path]);
  _must('chmod', ['0711', parent.path]);

  // Run the package from a copy the user owns, under the world-traversable
  // temp dir: a CI checkout lives under /home/<runner>, which other users
  // cannot traverse, so the user could not even cd into the checkout itself.
  final pkg = Directory('${base.path}/pkg')..createSync();
  final project = Directory.current.path;
  for (final entry in ['pubspec.yaml', 'lib', 'test']) {
    _must('cp', ['-a', '$project/$entry', '${pkg.path}/']);
  }
  _must('chown', ['-R', '$user:$user', pkg.path]);

  final env = <String, String>{
    'PATH': Platform.environment['PATH'] ?? '/usr/local/bin:/usr/bin:/bin',
    'HOME': '/home/$user',
    'PUB_CACHE': '/home/$user/.pub-cache',
    'BOX_PARENT': parent.path,
    'BOX_SUIT_NAME': 'suit',
  };
  final exports = env.entries
      .map((e) => "export ${e.key}='${e.value}'")
      .join('; ');
  final result = Process.runSync('su', [
    user,
    '-c',
    "$exports; cd '${pkg.path}' && dart pub get && "
        'dart test test/box_layout_test.dart',
  ]);
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exit(result.exitCode == 0 ? 0 : 1);
}

int _uid() {
  final out = Process.runSync('id', ['-u']).stdout;
  return out is String
      ? int.parse(out.trim())
      : throw StateError('id -u gave no text');
}

void _must(String cmd, List<String> args) {
  final r = Process.runSync(cmd, args);
  if (r.exitCode != 0) {
    throw ProcessException(cmd, args, r.stderr.toString(), r.exitCode);
  }
}
