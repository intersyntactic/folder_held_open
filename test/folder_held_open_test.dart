import 'dart:io';

import 'package:is_folder_held_open/is_folder_held_open.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';
import 'package:test/test.dart';

NameInFolder name(String raw) => NameInFolder.parse(raw)!;

void main() {
  late Directory base;
  late Directory held;
  late OpenFolder folder;

  setUp(() {
    base = Directory.systemTemp.createTempSync('folder_held_open_');
    held = Directory('${base.path}/held')..createSync();
    Directory('${base.path}/other').createSync();
    File('${base.path}/other/case.txt').writeAsStringSync('outside');
    folder = OpenFolder.at(held);
  });

  tearDown(() {
    folder.close();
    base.deleteSync(recursive: true);
  });

  String readBeneath(String path) {
    final file = folder.fileBeneath(RelativePath(path), forWriting: false);
    try {
      return String.fromCharCodes(file.readUpTo(1 << 16));
    } finally {
      file.close();
    }
  }

  test('the kernel calls are known here', () {
    expect(kernelCallsKnownHere, isTrue);
  });

  group('NameInFolder', () {
    test('is one name, spelled as UTF-8 will write it', () {
      for (final bad in [
        '',
        '.',
        '..',
        'a/b',
        '/abs',
        'nul\u0000',
        'lone\uD800',
        '\uDC00',
      ]) {
        expect(NameInFolder.parse(bad), isNull, reason: bad);
      }
      expect(NameInFolder.parse('ok \u{1F600}.txt')?.value, 'ok \u{1F600}.txt');
      expect(NameInFolder.parse('...')?.value, '...');
    });

    test('staged starts with its prefix, and is a new name each time', () {
      final a = NameInFolder.staged(name('.fetch-'));
      final b = NameInFolder.staged(name('.fetch-'));
      expect(a.value, startsWith('.fetch-'));
      expect(a.value.length, greaterThan('.fetch-'.length));
      expect(NameInFolder.parse(a.value)?.value, a.value);
      expect(a.value, isNot(b.value));
    });
  });

  group('beneath the folder', () {
    test('a link that stays inside is followed', () {
      Directory('${held.path}/real').createSync();
      File('${held.path}/real/a.txt').writeAsStringSync('in');
      Link('${held.path}/alias').createSync('real');
      expect(readBeneath('alias/a.txt'), 'in');
    });

    test('a .. above the folder is refused', () {
      expect(
        () => folder.folderBeneath(RelativePath('..')),
        throwsA(isA<LeavesTheFolder>()),
      );
      expect(
        () => readBeneath('../other/case.txt'),
        throwsA(isA<LeavesTheFolder>()),
      );
    });

    test('a relative link that climbs out is refused', () {
      Link('${held.path}/up').createSync('../other');
      expect(() => readBeneath('up/case.txt'), throwsA(isA<LeavesTheFolder>()));
    });

    test('an absolute link is refused, even one that lands inside', () {
      File('${held.path}/real.txt').writeAsStringSync('kept');
      Link('${held.path}/abs.txt').createSync('${held.path}/real.txt');
      expect(() => readBeneath('abs.txt'), throwsA(isA<LeavesTheFolder>()));
    });

    test('whereBeneath says where a file opened through a link is', () {
      Directory('${held.path}/real').createSync();
      File('${held.path}/real/a.txt').writeAsStringSync('in');
      Link('${held.path}/alias').createSync('real/a.txt');
      final file = folder.fileBeneath(RelativePath('alias'), forWriting: false);
      addTearDown(file.close);
      expect(switch (folder.whereBeneath(file)) {
        Beneath(:final path) => path.value,
        final other => '$other',
      }, 'real/a.txt');
    });
  });

  group('one name here', () {
    test('fileHere never follows a link', () {
      File('${held.path}/real.txt').writeAsStringSync('x');
      Link('${held.path}/link.txt').createSync('real.txt');
      expect(
        () => folder.fileHere(name('link.txt'), forWriting: false),
        throwsA(isA<FileSystemException>()),
      );
      expect(
        () => folder.folderHere(name('link.txt')),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('a missing name is PathNotFoundException', () {
      expect(
        () => folder.fileHere(name('gone'), forWriting: false),
        throwsA(isA<PathNotFoundException>()),
      );
    });

    test('createFileHere refuses a name that is taken, a link included', () {
      File('${held.path}/taken').writeAsStringSync('kept');
      Link('${held.path}/dangling').createSync('../other/planted.txt');
      for (final taken in ['taken', 'dangling']) {
        expect(
          () => folder.createFileHere(name(taken), 0x180),
          throwsA(isA<FileSystemException>()),
          reason: taken,
        );
      }
      expect(File('${held.path}/taken').readAsStringSync(), 'kept');
      expect(File('${base.path}/other/planted.txt').existsSync(), isFalse);
    });

    test('write, stat, rename: the staged file lands under its name', () {
      final staged = NameInFolder.staged(name('.t-'));
      final file = folder.createFileHere(staged, 0x180);
      try {
        file.writeAll('hello'.codeUnits);
        file.setMode(0x120);
        final stat = file.stat();
        expect(stat.kind, OpenedKind.regularFile);
        expect(stat.mode, 0x120);
      } finally {
        file.close();
      }
      folder.renameHere(staged, name('final.txt'));
      expect(File('${held.path}/final.txt').readAsStringSync(), 'hello');
      expect(File('${held.path}/${staged.value}').existsSync(), isFalse);
    });

    test('publishHere never replaces, renameHere does', () {
      File('${held.path}/a').writeAsStringSync('a');
      File('${held.path}/b').writeAsStringSync('b');
      expect(
        () => folder.publishHere(name('a'), name('b')),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${held.path}/b').readAsStringSync(), 'b');
      folder.renameHere(name('a'), name('b'));
      expect(File('${held.path}/b').readAsStringSync(), 'a');
    });

    test('make, open and remove a folder', () {
      folder.makeFolderHere(name('sub'), 0x1C0);
      final sub = folder.folderHere(name('sub'));
      sub.close();
      expect(isLinkHere(folder, 'sub'), isFalse);
      folder.removeFolderHere(name('sub'));
      expect(Directory('${held.path}/sub').existsSync(), isFalse);
    });

    test('isLinkHere tells a link from a file and from nothing', () {
      File('${held.path}/f').writeAsStringSync('x');
      Link('${held.path}/l').createSync('f');
      expect(isLinkHere(folder, 'l'), isTrue);
      expect(isLinkHere(folder, 'f'), isFalse);
      expect(isLinkHere(folder, 'gone'), isFalse);
    });
  });

  group('a folder held open', () {
    test('removed and remade under its path, calls fail rather than '
        'reach the new one', () {
      held.deleteSync(recursive: true);
      Directory(held.path).createSync();
      expect(
        () => folder.createFileHere(name('late'), 0x180),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${held.path}/late').existsSync(), isFalse);
    });
  });

  group('closed', () {
    test('a file: any use after, a second close included, is a StateError', () {
      final file = folder.createFileHere(name('f'), 0x180);
      file.close();
      expect(() => file.writeAll([1]), throwsStateError);
      expect(() => file.readUpTo(1), throwsStateError);
      expect(file.stat, throwsStateError);
      expect(file.close, throwsStateError);
    });

    test('a folder: the same', () {
      final again = OpenFolder.at(held);
      again.close();
      expect(
        () => again.fileHere(name('f'), forWriting: false),
        throwsStateError,
      );
      expect(again.close, throwsStateError);
    });
  });

  group('whereBeneath', () {
    test('a file removed since it was opened is NotBeneath', () {
      File('${held.path}/gone.txt').writeAsStringSync('x');
      final file = folder.fileBeneath(
        RelativePath('gone.txt'),
        forWriting: false,
      );
      addTearDown(file.close);
      File('${held.path}/gone.txt').deleteSync();
      expect(folder.whereBeneath(file), isA<NotBeneath>());
    });

    test('a name removed while a hard link outside keeps the file is '
        'NotBeneath', () {
      File('${held.path}/a.txt').writeAsStringSync('x');
      expect(
        Process.runSync('ln', [
          '${held.path}/a.txt',
          '${base.path}/other/b.txt',
        ]).exitCode,
        0,
      );
      final file = folder.fileBeneath(RelativePath('a.txt'), forWriting: false);
      addTearDown(file.close);
      File('${held.path}/a.txt').deleteSync();
      expect(folder.whereBeneath(file), isA<NotBeneath>());
    });

    test('a removed name whose stale path now names another file is '
        'NotBeneath', () {
      File('${held.path}/a.txt').writeAsStringSync('x');
      final file = folder.fileBeneath(RelativePath('a.txt'), forWriting: false);
      addTearDown(file.close);
      File('${held.path}/a.txt').deleteSync();
      // What Linux calls the open now, as a real file.
      File('${held.path}/a.txt (deleted)').writeAsStringSync('planted');
      expect(folder.whereBeneath(file), isA<NotBeneath>());
    });

    test('a folder held at / has its files beneath it', () {
      File('${held.path}/a.txt').writeAsStringSync('x');
      final top = OpenFolder.at(Directory('/'));
      addTearDown(top.close);
      final file = folder.fileBeneath(RelativePath('a.txt'), forWriting: false);
      addTearDown(file.close);
      final real = held.resolveSymbolicLinksSync().substring(1);
      expect(switch (top.whereBeneath(file)) {
        Beneath(:final path) => path.value,
        final other => '$other',
      }, '$real/a.txt');
    });
  });

  group('the identity of an open file', () {
    test('is the same for two opens of one file, and a hard link to it; '
        'different for another file', () {
      File('${held.path}/a').writeAsStringSync('x');
      File('${held.path}/b').writeAsStringSync('x');
      expect(
        Process.runSync('ln', ['${held.path}/a', '${held.path}/hard']).exitCode,
        0,
      );
      final ids = [
        for (final n in ['a', 'a', 'hard', 'b'])
          (() {
            final f = folder.fileBeneath(RelativePath(n), forWriting: false);
            try {
              return f.stat().identity;
            } finally {
              f.close();
            }
          })(),
      ];
      expect(ids[1], ids[0]);
      expect(ids[2], ids[0]);
      expect(ids[3], isNot(ids[0]));
    });
  });
}

bool isLinkHere(OpenFolder folder, String raw) =>
    folder.isLinkHere(NameInFolder.parse(raw)!);
