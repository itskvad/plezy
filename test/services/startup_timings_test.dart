import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/startup_diagnostics.dart';
import 'package:plezy/services/startup_timings.dart';

void main() {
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
}
