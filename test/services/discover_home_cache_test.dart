import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/services/discover_home_cache.dart';

void main() {
  DiscoverHomeSnapshot snapshot(String title) => DiscoverHomeSnapshot(
    onDeck: const [],
    copies: const {},
    hubs: [MediaHub(id: 'recent', title: title, type: 'movie', items: const [])],
    hasMoreContinueWatching: false,
    savedAt: DateTime.utc(2026),
  );

  test('coalesced callers await the newest persisted snapshot', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-cache-latest');
    addTearDown(() => directory.delete(recursive: true));
    final entered = Completer<void>();
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    var calls = 0;
    final cache = DiscoverHomeCache(
      directoryProvider: () async {
        if (++calls == 1) {
          entered.complete();
          await release.future;
        }
        return directory;
      },
    );
    final active = cache.write('a', snapshot('active'));
    await entered.future.timeout(const Duration(seconds: 10));
    final earlier = cache.write('a', snapshot('earlier'));
    final latest = cache.write('a', snapshot('latest'));
    final shared = identical(earlier, latest);
    release.complete();
    await Future.wait([active, earlier, latest]);
    expect(shared, isTrue);
    expect(calls, 2);
    expect((await cache.read('a'))!.hubs.single.title, 'latest');
  });

  test('pending writes coalesce only across the same cache and profile', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-cache-coalesce');
    addTearDown(() => directory.delete(recursive: true));
    final entered = Completer<void>();
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    var calls = 0;
    final cache = DiscoverHomeCache(
      directoryProvider: () async {
        if (++calls == 1) {
          entered.complete();
          await release.future;
        }
        return directory;
      },
    );
    final active = cache.write('a', snapshot('active'));
    await entered.future.timeout(const Duration(seconds: 10));
    final superseded = cache.write('a', snapshot('superseded'));
    final latest = cache.write('a', snapshot('latest'));
    final shared = identical(superseded, latest);
    final other = cache.write('b', snapshot('other'));
    final afterOther = cache.write('a', snapshot('after other'));
    release.complete();
    await Future.wait([active, superseded, latest, other, afterOther]);
    expect(shared, isTrue);
    expect(calls, 4);
    expect((await cache.read('a'))!.hubs.single.title, 'after other');
    expect((await cache.read('b'))!.hubs.single.title, 'other');
  });

  test('clear separates pending writes', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-cache-barriers');
    addTearDown(() => directory.delete(recursive: true));
    final entered = Completer<void>();
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    var calls = 0;
    final cache = DiscoverHomeCache(
      directoryProvider: () async {
        if (++calls == 1) {
          entered.complete();
          await release.future;
        }
        return directory;
      },
    );
    final active = cache.write('a', snapshot('active'));
    await entered.future.timeout(const Duration(seconds: 10));
    final beforeClear = cache.write('a', snapshot('before clear'));
    final clear = cache.clear('a');
    final afterClear = cache.write('a', snapshot('after clear'));
    final shared = identical(beforeClear, afterClear);
    release.complete();
    await Future.wait([active, beforeClear, clear, afterClear]);
    expect(shared, isFalse);
    expect(calls, 4);
    expect((await cache.read('a'))!.hubs.single.title, 'after clear');
  });

  test('different instances are barriers and new sessions survive clearAll', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-cache-sessions');
    addTearDown(() => directory.delete(recursive: true));
    final entered = Completer<void>();
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    var calls = 0;
    Future<Directory> provider() async {
      if (++calls == 1) {
        entered.complete();
        await release.future;
      }
      return directory;
    }

    final first = DiscoverHomeCache(directoryProvider: provider);
    final second = DiscoverHomeCache(directoryProvider: provider);
    final active = first.write('a', snapshot('active'));
    await entered.future.timeout(const Duration(seconds: 10));
    final queued = first.write('a', snapshot('queued'));
    final barrier = second.write('a', snapshot('other instance'));
    final tail = first.write('a', snapshot('tail'));
    final shared = identical(queued, tail);
    final logout = first.clearAll();
    final fresh = DiscoverHomeCache(directoryProvider: provider);
    final freshWrite = fresh.write('a', snapshot('fresh'));
    release.complete();
    await Future.wait([active, queued, barrier, tail, logout, freshWrite]);
    expect(shared, isFalse);
    expect(calls, 3); // Active write, clearAll, and fresh write only.
    expect((await fresh.read('a'))!.hubs.single.title, 'fresh');
  });

  test('failed writes complete and do not block later writes', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-cache-error');
    addTearDown(() => directory.delete(recursive: true));
    var fail = true;
    final cache = DiscoverHomeCache(
      directoryProvider: () async {
        if (fail) throw const FileSystemException('test failure');
        return directory;
      },
    );
    await cache.write('a', snapshot('failed'));
    fail = false;
    await cache.write('a', snapshot('recovered'));
    expect((await cache.read('a'))!.hubs.single.title, 'recovered');
  });

  test('hub JSON round-trips every field the home cache renders', () {
    const hub = MediaHub(
      id: 'home.recent',
      identifier: 'home.recent',
      title: 'Recently Added',
      type: 'movie',
      items: [],
      size: 4,
      more: true,
      libraryId: '1',
      serverId: 'server-1',
      serverName: 'Plex',
    );

    final restored = MediaHub.fromJson(hub.toJson());

    expect(restored.id, hub.id);
    expect(restored.identifier, hub.identifier);
    expect(restored.title, hub.title);
    expect(restored.type, hub.type);
    expect(restored.size, hub.size);
    expect(restored.more, hub.more);
    expect(restored.libraryId, hub.libraryId);
    expect(restored.serverId, hub.serverId);
    expect(restored.serverName, hub.serverName);
    expect(restored.items, isEmpty);
  });

  test('snapshot writes and reads per profile, ignoring other profiles', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-discover-cache');
    addTearDown(() => directory.delete(recursive: true));
    final cache = DiscoverHomeCache(directoryProvider: () async => directory);
    final snapshot = DiscoverHomeSnapshot(
      onDeck: const [],
      copies: const {},
      hubs: const [MediaHub(id: 'home.recent', title: 'Recently Added', type: 'movie', items: [])],
      hasMoreContinueWatching: false,
      savedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    );

    // A slash and a space exercise the filename-safe key encoding.
    await cache.write('local user/1', snapshot);

    final restored = await cache.read('local user/1');
    expect(restored, isNotNull);
    expect(restored!.hubs.single.title, 'Recently Added');
    expect(restored.savedAt, snapshot.savedAt);
    expect(restored.hasMoreContinueWatching, isFalse);
    expect(await cache.read('local user/2'), isNull);
  });

  test('read tolerates missing and corrupt snapshots and recovers on the next hit', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-discover-cache-read');
    addTearDown(() => directory.delete(recursive: true));
    final cache = DiscoverHomeCache(directoryProvider: () async => directory);

    expect(await cache.read('profile'), isNull);
    await cache.write('profile', snapshot('valid'));
    expect((await cache.read('profile'))!.hubs.single.title, 'valid');

    final files = await Directory('${directory.path}/discover_home').list().where((entry) => entry is File).toList();
    expect(files, hasLength(1));
    await (files.single as File).writeAsString('{invalid json');
    expect(await cache.read('profile'), isNull);

    await cache.write('profile', snapshot('recovered'));
    expect((await cache.read('profile'))!.hubs.single.title, 'recovered');
  });

  test('clearAll invalidates writes queued by pre-logout cache instances', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-discover-cache-clear');
    addTearDown(() => directory.delete(recursive: true));
    final snapshot = DiscoverHomeSnapshot(
      onDeck: const [],
      copies: const {},
      hubs: const [MediaHub(id: 'home.recent', title: 'Stale', type: 'movie', items: [])],
      hasMoreContinueWatching: false,
      savedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    );

    final beforeLogout = DiscoverHomeCache(directoryProvider: () async => directory);
    await DiscoverHomeCache(directoryProvider: () async => directory).clearAll();

    // A session that outlives the logout must not recreate the deleted file.
    await beforeLogout.write('profile-a', snapshot);
    expect(await beforeLogout.read('profile-a'), isNull);

    final afterLogout = DiscoverHomeCache(directoryProvider: () async => directory);
    await afterLogout.write('profile-a', snapshot);
    expect(await afterLogout.read('profile-a'), isNotNull);
  });
}
