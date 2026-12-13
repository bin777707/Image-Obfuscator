// Flutter's Android build writes the complete package notices into NOTICES.Z. This project
// has no runtime license collectors. Keep the payload as the source of truth, never a manually
// curated subset. No widgets, BuildContexts, channels or UI callbacks enter either worker.
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

class NoticeGroup {
  NoticeGroup(this.name, this.documents) : searchKey = name.toLowerCase();
  final String name, searchKey;
  final List<String> documents;
}

class NoticeIndex {
  const NoticeIndex(this.groups, this.count);
  final List<NoticeGroup> groups;
  final int count;

  List<NoticeGroup> matching(String input) {
    final query = input.trim().toLowerCase();
    if (query.isEmpty) return groups;
    return [
      for (final group in groups)
        if (group.searchKey.contains(query)) group,
    ];
  }
}

// Parse once, off the UI isolate. A statement shared by multiple packages is kept only once
// as a String, and all package associations and their original ordering are retained.
NoticeIndex indexNotices(Uint8List data) {
  final all = utf8.decode(gzip.decode(data));
  final byName = <String, List<String>>{};
  final separator = '\n${'-' * 80}\n';
  int count = 0;
  for (final chunk in all.split(separator)) {
    if (chunk.trim().isEmpty) continue;
    final split = chunk.indexOf('\n\n');
    final names = split > 0 ? chunk.substring(0, split).split('\n') : ['其他声明'];
    final text = split > 0 ? chunk.substring(split + 2) : chunk;
    for (final name in names) {
      (byName[name] ??= []).add(text);
    }
    count++;
  }
  if (byName.isEmpty) throw const FormatException('Missing notices');
  final groups = [for (final e in byName.entries) NoticeGroup(e.key, e.value)];
  groups.sort((a, b) {
    if (a.name == b.name) return 0;
    if (a.name == 'flutter') return -1;
    if (b.name == 'flutter') return 1;
    final n = a.searchKey.compareTo(b.searchKey);
    return n != 0 ? n : a.name.compareTo(b.name);
  });
  return NoticeIndex(groups, count);
}

class NoticeLine {
  const NoticeLine(this.document, this.text, this.indent, this.first);
  final String text;
  final int document, indent;
  final bool first;
  bool get centered => indent == LicenseParagraph.centeredIndent;
  static const limit = 640;
}

// Run Flutter's own license paragraph parser only for the requested package. Split very
// long paragraphs for bounded Text layout. Keep the untouched raw text for the Copy action.
List<NoticeLine> prepareNotices(List<String> documents) {
  final lines = <NoticeLine>[];
  for (final (index, raw) in documents.indexed) {
    final entry = LicenseEntryWithLineBreaks(const [], raw);
    var first = true;
    for (final p in entry.paragraphs) {
      final s = p.text;
      int start = 0;
      while (start < s.length) {
        int end = start + NoticeLine.limit;
        if (end >= s.length) {
          end = s.length;
        } else {
          final word = s.lastIndexOf(' ', end - 1);
          if (word > start + NoticeLine.limit ~/ 2) end = word + 1;
          if ((s.codeUnitAt(end - 1) & 0xfc00) == 0xd800) end--;
        }
        lines.add(NoticeLine(index, s.substring(start, end), p.indent, first));
        start = end;
        first = false;
      }
    }
    if (first) lines.add(NoticeLine(index, raw, 0, true));
  }
  return lines;
}

Future<NoticeIndex> _readIndex() async {
  final bytes = await rootBundle.load('NOTICES.Z');
  return compute(
    indexNotices,
    Uint8List.sublistView(bytes),
    debugLabel: 'Index third-party notices',
  );
}

Future<List<NoticeLine>> _readLines(List<String> documents) =>
    compute(prepareNotices, documents, debugLabel: 'Layout license text');

/// Per-app cache. Concurrent opens share one future. A failed load is evicted so both
/// Retry and reopening are safe. Cache data only, never retain a route or any Text widgets.
class NoticeLibrary {
  NoticeLibrary({this.indexLoader = _readIndex, this.lineLoader = _readLines});
  final Future<NoticeIndex> Function() indexLoader;
  final Future<List<NoticeLine>> Function(List<String>) lineLoader;
  Future<NoticeIndex>? _index;
  final _recent = LinkedHashMap<NoticeGroup, Future<List<NoticeLine>>>();
  static const maxRecent = 3;

  Future<NoticeIndex> index() => _index ??= _open();
  Future<NoticeIndex> _open() async {
    try {
      return await Future<NoticeIndex>.sync(indexLoader);
    } catch (_) {
      _index = null;
      rethrow;
    }
  }

  Future<List<NoticeLine>> lines(NoticeGroup group) {
    final cached = _recent.remove(group);
    if (cached != null) return _recent[group] = cached;
    if (_recent.length >= maxRecent) _recent.remove(_recent.keys.first);
    late final Future<List<NoticeLine>> result;
    result = Future<List<NoticeLine>>.sync(() => lineLoader(group.documents))
        .catchError((Object e, StackTrace stack) {
          if (identical(_recent[group], result)) _recent.remove(group);
          Error.throwWithStackTrace(e, stack);
        });
    return _recent[group] = result;
  }

  void trim() => _recent.clear();
}
