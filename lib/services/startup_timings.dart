import '../utils/app_logger.dart';
import 'startup_diagnostics.dart';

/// Fixed labels keep user and server data out of timing output.
enum StartupTimingEvent {
  preferences,
  crashReporting,
  locale,
  windowManager,
  deviceCapabilities,
  certificateTrust,
  storage,
  database,
  imageCache,
  downloadStorage,
  appFrame,
  cachedHomeReady,
  networkHubsReady,
  networkOnDeckReady,
  homeContentFrame;

  static StartupTimingEvent fromPhase(StartupPhase phase) => switch (phase) {
    StartupPhase.preferences => preferences,
    StartupPhase.crashReporting => crashReporting,
    StartupPhase.locale => locale,
    StartupPhase.windowManager => windowManager,
    StartupPhase.deviceCapabilities => deviceCapabilities,
    StartupPhase.certificateTrust => certificateTrust,
    StartupPhase.storage => storage,
    StartupPhase.database => database,
    StartupPhase.imageCache => imageCache,
    StartupPhase.downloadStorage => downloadStorage,
  };
}

/// Enable with --dart-define=PLEZY_STARTUP_TIMINGS=true for a diagnostic build.
/// Gate durations include failures and timeouts. Concurrent durations overlap
/// and must not be summed. Frame means a Flutter framework post-frame callback.
/// Home ready markers indicate data available to the provider. homeContentFrame
/// indicates a current, active Discover framework frame with content available.
/// Lazy rows and artwork may render later. Neither measures display presentation.
class StartupTimings {
  /// Whether a Discover framework frame is eligible for the content marker.
  static bool canReportHomeFrame({
    required bool activeTab,
    required bool currentRoute,
    required bool covered,
    required bool hasContent,
    required bool reported,
  }) => activeTab && currentRoute && !covered && hasContent && !reported;

  StartupTimings({required int Function() now, required void Function(String) emit})
    : _now = now,
      _emit = emit,
      _start = now();

  static const enabled = bool.fromEnvironment('PLEZY_STARTUP_TIMINGS');
  static final instance = StartupTimings(
    now: _monotonicMilliseconds,
    emit: (message) => appLogger.i('StartupTiming $message'),
  );
  static void start() => instance.now();
  static final _clock = Stopwatch()..start();
  static int _monotonicMilliseconds() => _clock.elapsedMilliseconds;

  final int Function() _now;
  final void Function(String) _emit;
  final int _start;
  final _seen = <StartupTimingEvent>{};

  int now() => _now();

  /// Each event is emitted at most once per recorder lifetime.
  void mark(StartupTimingEvent event, {int? startedAt}) {
    if (!_seen.add(event)) return;
    final end = _now();
    _emit(
      '${event.name} elapsed_ms=${end - _start}'
      '${startedAt == null ? '' : ' duration_ms=${end - startedAt}'}',
    );
  }
}
