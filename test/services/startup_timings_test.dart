import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/startup_diagnostics.dart';
import 'package:plezy/services/startup_timings.dart';

void main() {
  test('home hub stages are claimed once per recorder', () {
    final timings = StartupTimings(now: () => 0, emit: (_) {});
    expect(timings.claimHomeHubStages(), isTrue);
    expect(timings.claimHomeHubStages(), isFalse);
    expect(timings.claimHomeHubStages(), isFalse);
    final other = StartupTimings(now: () => 0, emit: (_) {});
    expect(other.claimHomeHubStages(), isTrue);
  });

  test('hub timing markers contain only fixed labels and numeric timings', () {
    var time = 0;
    final lines = <String>[];
    final timings = StartupTimings(now: () => time, emit: lines.add);
    const events = [
      StartupTimingEvent.plexGlobalHubRequest,
      StartupTimingEvent.plexGlobalHubProcessing,
      StartupTimingEvent.plexGlobalHubMapping,
      StartupTimingEvent.homeMusicHubFetch,
    ];
    for (final event in events) {
      final start = time;
      time += 5;
      timings.mark(event, startedAt: start);
      timings.mark(event, startedAt: start);
    }
    expect(lines, [
      'plexGlobalHubRequest elapsed_ms=5 duration_ms=5',
      'plexGlobalHubProcessing elapsed_ms=10 duration_ms=5',
      'plexGlobalHubMapping elapsed_ms=15 duration_ms=5',
      'homeMusicHubFetch elapsed_ms=20 duration_ms=5',
    ]);
  });

  test('startup gap markers emit fixed labels and numeric durations', () {
    var time = 0;
    final lines = <String>[];
    final timings = StartupTimings(now: () => time, emit: lines.add);
    const events = [
      StartupTimingEvent.initialProfileReload,
      StartupTimingEvent.profileReload,
      StartupTimingEvent.connectionBootstrap,
      StartupTimingEvent.connectionPrune,
      StartupTimingEvent.connectivityWait,
      StartupTimingEvent.connectionList,
      StartupTimingEvent.initialLink,
      StartupTimingEvent.binderStart,
      StartupTimingEvent.bindFirstOnlineOrSettle,
      StartupTimingEvent.downloadMetadataRefresh,
      StartupTimingEvent.routeHandoff,
      StartupTimingEvent.cacheHydrationStart,
      StartupTimingEvent.homeSnapshotPath,
      StartupTimingEvent.homeSnapshotExists,
      StartupTimingEvent.homeSnapshotFileRead,
    ];
    for (final event in events) {
      final start = time;
      time += 4;
      timings.mark(event, startedAt: start);
    }
    expect(lines, hasLength(events.length));
    for (var i = 0; i < events.length; i++) {
      expect(lines[i], '${events[i].name} elapsed_ms=${(i + 1) * 4} duration_ms=4');
    }
  });

  test('replaces the timing snapshot and removes staging after successive writes', () async {
    final directory = await Directory.systemTemp.createTemp('plezy-timing-test-');
    addTearDown(() => directory.delete(recursive: true));
    await StartupTimings.writeSnapshot(directory, 'appFrame elapsed_ms=10\n');
    await StartupTimings.writeSnapshot(directory, 'appFrame elapsed_ms=11\n');
    final target = File('${directory.path}${Platform.pathSeparator}startup-timings.txt');
    expect(await target.readAsString(), 'appFrame elapsed_ms=11\n');
    expect(await directory.list().length, 1);
  });
  test('home frame requires an active, uncovered current route with content', () {
    bool eligible({
      bool active = true,
      bool current = true,
      bool covered = false,
      bool content = true,
      bool reported = false,
    }) => StartupTimings.canReportHomeFrame(
      activeTab: active,
      currentRoute: current,
      covered: covered,
      hasContent: content,
      reported: reported,
    );
    expect(eligible(active: false), isFalse);
    expect(eligible(current: false), isFalse);
    expect(eligible(covered: true), isFalse);
    expect(eligible(content: false), isFalse);
    expect(eligible(), isTrue);
    expect(eligible(reported: true), isFalse);
  });
  test('timings are disabled by default', () {
    expect(StartupTimings.enabled, isFalse);
  });

  test('no file work before a deferred flush and failed writes are contained', () async {
    final writes = <String>[];
    final timings = StartupTimings(
      now: () => 10,
      emit: (_) {},
      save: (contents) async {
        writes.add(contents);
        throw StateError('private failure');
      },
    );
    timings.mark(StartupTimingEvent.database, startedAt: 5);
    expect(writes, isEmpty);
    await timings.flush();
    expect(writes, ['database elapsed_ms=0 duration_ms=5\n']);
    timings.mark(StartupTimingEvent.appFrame);
    await timings.flush();
    expect(writes.last, 'database elapsed_ms=0 duration_ms=5\nappFrame elapsed_ms=0\n');
  });

  test('records fixed labels and monotonic durations once across overlapping phases', () {
    var time = 100;
    final lines = <String>[];
    final timings = StartupTimings(now: () => time, emit: lines.add);
    final started = timings.now();
    time = 110;
    final secondStarted = timings.now();
    time = 125;
    timings.mark(StartupTimingEvent.fromPhase(StartupPhase.database), startedAt: started);
    time = 130;
    timings.mark(StartupTimingEvent.storage, startedAt: secondStarted);
    timings.mark(StartupTimingEvent.database, startedAt: started);
    timings.mark(StartupTimingEvent.appFrame);
    expect(lines, [
      'database elapsed_ms=25 duration_ms=25',
      'storage elapsed_ms=30 duration_ms=20',
      'appFrame elapsed_ms=30',
    ]);
  });

  test('records an accumulated subphase duration', () {
    final lines = <String>[];
    final timings = StartupTimings(now: () => 20, emit: lines.add);
    timings.mark(StartupTimingEvent.homeHubPostProcessing, durationMs: 7);
    expect(lines, ['homeHubPostProcessing elapsed_ms=0 duration_ms=7']);
  });

  test('snapshot phases record only fixed labels and elapsed durations', () {
    final lines = <String>[];
    var time = 0;
    final timings = StartupTimings(now: () => time, emit: lines.add);
    for (final event in [
      StartupTimingEvent.homeSnapshotRead,
      StartupTimingEvent.homeSnapshotDecode,
      StartupTimingEvent.homeSnapshotMapBuild,
    ]) {
      final start = time;
      time += 3;
      timings.mark(event, startedAt: start);
    }
    expect(lines, [
      'homeSnapshotRead elapsed_ms=3 duration_ms=3',
      'homeSnapshotDecode elapsed_ms=6 duration_ms=3',
      'homeSnapshotMapBuild elapsed_ms=9 duration_ms=3',
    ]);
  });
}
