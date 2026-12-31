import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/widgets/tv_browse_hub_state.dart';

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

MediaItem _item(String id) => MediaItem(id: id, backend: MediaBackend.plex, kind: MediaKind.movie);

MediaHub _hub(List<MediaItem> items, {String id = 'recent', bool more = false, String? serverId}) =>
    MediaHub(id: id, title: 'Recent', type: 'movie', items: items, more: more, serverId: serverId);

void main() {
  test('shared lists skip item reads during a partial hub refresh', () {
    final items = _CountingItems([for (var i = 0; i < 100; i++) _item('$i')]);
    final oldHubs = [
      _hub(items),
      _hub([_item('a')], id: 'other'),
    ];
    final newHubs = [
      _hub(items),
      _hub([_item('b')], id: 'other'),
    ];

    expect(sameBrowseHubsState(oldHubs, oldHubs), isTrue);
    expect(browseHubStateChanged(oldHubs, newHubs, 0), isFalse);
    expect(items.reads, 0);
    expect(sameBrowseHubsState(oldHubs, newHubs), isFalse);
    expect(items.reads, 0);
  });

  test('replacement lists retain key comparison and detect reordering', () {
    final a = _item('a');
    final b = _item('b');
    final oldItems = _CountingItems([a, b]);
    final newItems = _CountingItems([_item('a'), _item('b')]);
    final oldHubs = [_hub(oldItems)];
    expect(sameBrowseHubsState(oldHubs, [_hub(newItems)]), isTrue);
    expect(oldItems.reads, 2);
    expect(newItems.reads, 2);
    newItems[0] = b;
    newItems[1] = a;
    expect(sameBrowseHubsState(oldHubs, [_hub(newItems)]), isFalse);
  });

  test('metadata and shared-list mutations preserve existing comparison semantics', () {
    final items = [_item('a')];
    final oldHubs = [_hub(items)];
    expect(browseHubStateChanged(oldHubs, [_hub(items, more: true)], 0), isTrue);
    expect(browseHubStateChanged(oldHubs, [_hub(items, serverId: 'other')], 0), isTrue);
    // Both versions refer to the same live list. The old implementation also
    // saw the mutation on both sides and had no earlier snapshot to compare.
    items[0] = _item('b');
    expect(browseHubStateChanged(oldHubs, [_hub(items)], 0), isFalse);
    items.add(_item('c'));
    expect(browseHubStateChanged(oldHubs, [_hub(items)], 0), isFalse);
    expect(browseHubStateChanged(oldHubs, [_hub(items)], -1), isTrue);
  });
}
