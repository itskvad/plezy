import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/utils/media_hub_ordering.dart';
import '../test_helpers/media_items.dart';

const Object _defaultServerId = Object();

class _CountingItems extends ListBase<MediaItem> {
  _CountingItems(this.items);
  final List<MediaItem> items;
  int reads = 0;
  @override
  int get length => items.length;
  @override
  set length(int value) => items.length = value;
  @override
  MediaItem operator [](int index) {
    reads++;
    return items[index];
  }

  @override
  void operator []=(int index, MediaItem value) => items[index] = value;
}

MediaLibrary _library(String id, {ServerId? serverId}) {
  return MediaLibrary(
    id: id,
    backend: MediaBackend.plex,
    title: 'Library $id',
    kind: MediaKind.movie,
    serverId: serverId ?? ServerId('server'),
  );
}

MediaItem _item(String id, {String? libraryId, Object? serverId = _defaultServerId}) {
  return testMediaItem(
    id: id,
    backend: MediaBackend.plex,
    kind: MediaKind.movie,
    libraryId: libraryId,
    serverId: identical(serverId, _defaultServerId) ? ServerId('server') : serverId as ServerId?,
  );
}

MediaHub _hub(String id, {String? libraryId, Object? serverId = _defaultServerId, List<MediaItem> items = const []}) {
  return MediaHub(
    id: id,
    title: id,
    type: 'movie',
    libraryId: libraryId,
    serverId: identical(serverId, _defaultServerId) ? ServerId('server') : serverId as ServerId?,
    items: items,
  );
}

void main() {
  group('sortMediaHubsByLibraryOrder', () {
    test('keeps identical hub IDs on different servers separate', () {
      final hubs = [
        _hub('recent', libraryId: '1', serverId: ServerId('a')),
        _hub('recent', libraryId: '1', serverId: ServerId('b')),
      ];
      final original = List<MediaHub>.of(hubs);
      expect(
        sortMediaHubsByLibraryOrder(hubs, [
          _library('1', serverId: ServerId('b')),
          _library('1', serverId: ServerId('a')),
        ]),
        isTrue,
      );
      expect(hubs, [same(original[1]), same(original[0])]);
    });

    test('scans each promoted hub once regardless of sort comparisons', () {
      final lists = [
        for (var i = 0; i < 12; i++)
          _CountingItems([for (var j = 0; j < 8; j++) _item('$i-$j', libraryId: '${12 - i}')]),
      ];
      final hubs = [for (var i = 0; i < lists.length; i++) _hub('$i', items: lists[i])];
      expect(sortMediaHubsByLibraryOrder(hubs, [for (var i = 1; i <= 12; i++) _library('$i')]), isTrue);
      expect(hubs.map((hub) => hub.id), [for (var i = 11; i >= 0; i--) '$i']);
      expect(lists.map((list) => list.reads), everyElement(8));
    });

    test('sorts explicit library hubs by library order', () {
      final hubs = [_hub('movies', libraryId: '1'), _hub('anime', libraryId: '3'), _hub('shows', libraryId: '2')];

      final changed = sortMediaHubsByLibraryOrder(hubs, [_library('3'), _library('1'), _library('2')]);

      expect(changed, isTrue);
      expect(hubs.map((hub) => hub.id), ['anime', 'movies', 'shows']);
    });

    test('uses item library ids for promoted hubs', () {
      final hubs = [
        _hub('recent-movies', items: [_item('movie', libraryId: '1')]),
        _hub('recent-tv', items: [_item('episode', libraryId: '2')]),
      ];

      final changed = sortMediaHubsByLibraryOrder(hubs, [_library('2'), _library('1')]);

      expect(changed, isTrue);
      expect(hubs.map((hub) => hub.id), ['recent-tv', 'recent-movies']);
    });

    test('uses the earliest ordered item library within mixed hubs', () {
      final hubs = [
        _hub('later', items: [_item('later', libraryId: '3')]),
        _hub(
          'mixed',
          items: [
            _item('last', libraryId: '4'),
            _item('first', libraryId: '1'),
          ],
        ),
      ];

      final changed = sortMediaHubsByLibraryOrder(hubs, [_library('1'), _library('3'), _library('4')]);

      expect(changed, isTrue);
      expect(hubs.map((hub) => hub.id), ['mixed', 'later']);
    });

    test('keeps equal and unknown hubs stable after known libraries', () {
      final hubs = [
        _hub('unknown-a'),
        _hub('second-a', libraryId: '2'),
        _hub('unknown-b', serverId: null, items: [_item('missing-server', libraryId: '1', serverId: null)]),
        _hub('first', libraryId: '1'),
        _hub('second-b', libraryId: '2'),
      ];

      final changed = sortMediaHubsByLibraryOrder(hubs, [_library('1'), _library('2')]);

      expect(changed, isTrue);
      expect(hubs.map((hub) => hub.id), ['first', 'second-a', 'second-b', 'unknown-a', 'unknown-b']);
    });

    test('returns false when the current order is already correct', () {
      final hubs = [_hub('first', libraryId: '1'), _hub('second', libraryId: '2')];

      final changed = sortMediaHubsByLibraryOrder(hubs, [_library('1'), _library('2')]);

      expect(changed, isFalse);
      expect(hubs.map((hub) => hub.id), ['first', 'second']);
    });
  });
}
