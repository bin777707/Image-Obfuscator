import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_shuffle/core/notices.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Real Flutter notices: two workers, all packages, all raw documents and bounded paragraphs',
    () async {
      final repo = NoticeLibrary();
      final cold = repo.index();
      expect(identical(cold, repo.index()), isTrue);
      final index = await cold;
      final bytes = Uint8List.sublistView(await rootBundle.load('NOTICES.Z'));
      final records = utf8.decode(gzip.decode(bytes)).split('\n${'-' * 80}\n');
      final reference = <String, List<String>>{};
      for (final text in records) {
        final offset = text.indexOf('\n\n');
        for (final p in text.substring(0, offset).split('\n')) {
          (reference[p] ??= []).add(text.substring(offset + 2));
        }
      }
      expect(index.groups.length, greaterThan(45));
      expect(index.count, records.length);
      expect(
        index.groups.map((group) => group.name).toSet(),
        reference.keys.toSet(),
      );
      expect(index.groups.first.name, 'flutter');
      expect(index.matching('  ICU  ').any((g) => g.name == 'icu'), true);
      expect(index.matching('no+such+library'), isEmpty);
      int bindings = 0;
      int paragraphs = 0;
      for (final group in index.groups) {
        expect(group.documents, reference[group.name], reason: group.name);
        bindings += group.documents.length;
        final rows = group.name == 'icu'
            ? await repo.lines(group)
            : prepareNotices(group.documents);
        final seen = rows.where((r) => r.first).map((r) => r.document);
        expect(seen, List.generate(group.documents.length, (i) => i));
        expect(
          rows.every((r) => r.text.length <= NoticeLine.limit),
          true,
          reason: group.name,
        );
        paragraphs += rows.length;
      }
      final heavy = index.groups.firstWhere((g) => g.name == 'icu');
      final detailed = await repo.lines(heavy);
      debugPrint(
        'Full bundle: ${index.groups.length} components, ${index.count} notices, $bindings bindings, $paragraphs blocks; icu: ${heavy.documents.length} notices in ${detailed.length} blocks',
      );
      expect(heavy.documents.length, greaterThan(120));
    },
  );
  test(
    'Multiple owners, Unicode boundaries, untouched copy text and invalid input',
    () {
      final raw = '${'x' * (NoticeLine.limit - 1)}🌅${'y' * 2000}';
      final sample = 'A\nB\n\n$raw\n${'-' * 80}\nA\n\nLast ©.';
      final bytes = Uint8List.fromList(gzip.encode(utf8.encode(sample)));
      final book = indexNotices(bytes);
      expect(book.count, 2);
      expect(book.groups.first.documents, [raw, 'Last ©.']);
      expect(book.groups.last.documents, [raw]);
      final pieces = prepareNotices([raw]);
      expect(pieces.length, greaterThan(2));
      expect(pieces.map((e) => e.text).join(), raw);
      for (final p in pieces) {
        expect(utf8.decode(utf8.encode(p.text)), p.text);
      }
      expect(() => indexNotices(Uint8List(6)), throwsA(anything));
      expect(
        () => indexNotices(Uint8List.fromList(gzip.encode([]))),
        throwsFormatException,
      );
    },
  );
  test(
    'Cached loads coalesce, evict least recently used, retry errors and trim on pressure',
    () async {
      int indexes = 0, loads = 0;
      final groups = [
        for (int i = 0; i < 6; i++) NoticeGroup('group_$i', ['Example $i']),
      ];
      final repo = NoticeLibrary(
        indexLoader: () async {
          if (++indexes == 1) throw const FormatException();
          return NoticeIndex(groups, groups.length);
        },
        lineLoader: (docs) async {
          if (++loads == 1) throw const FormatException();
          return prepareNotices(docs);
        },
      );
      await expectLater(repo.index(), throwsFormatException);
      await repo.index();
      await repo.index();
      expect(indexes, 2);
      await expectLater(repo.lines(groups[0]), throwsFormatException);
      final first = repo.lines(groups[0]);
      expect(identical(first, repo.lines(groups[0])), true);
      await first;
      await repo.lines(groups[1]);
      await repo.lines(groups[2]);
      await repo.lines(groups[0]);
      await repo.lines(groups[3]);
      expect(loads, 5);
      expect(identical(first, repo.lines(groups[0])), true);
      await repo.lines(groups[1]);
      expect(loads, 6);
      repo.trim();
      await repo.lines(groups[1]);
      expect(loads, 7);
      expect(indexes, 2);
    },
  );
}
