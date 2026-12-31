import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/startup_diagnostics.dart';
import 'package:plezy/services/startup_timings.dart';

void main() {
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
    expect(StartupTimings.enabled, const bool.fromEnvironment('PLEZY_STARTUP_TIMINGS'));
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
}
