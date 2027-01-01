import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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
  profileReload,
  initialProfileReload,
  connectionBootstrap,
  connectionPrune,
  connectivityWait,
  connectionList,
  initialLink,
  downloadMetadataRefresh,
  bindFirstOnlineOrSettle,
  binderStart,
  routeHandoff,
  cacheHydrationStart,
  homeSnapshotPath,
  homeSnapshotExists,
  homeSnapshotFileRead,
  cachedHomeReady,
  // First observed attempts, which may miss or fail. Read includes path and
  // existence checks. Decode includes isolate scheduling and transfer.
  homeSnapshotRead,
  homeSnapshotDecode,
  // Synchronous JSON-ready map construction only, excluding JSON encoding and I/O.
  homeSnapshotMapBuild,
  networkHubsReady,
  networkOnDeckReady,
  homeLibraryDiscovery,
  homeHubFanOut,
  homeHubPostProcessing,
  plexGlobalHubRequest,
  plexGlobalHubProcessing,
  plexGlobalHubMapping,
  homeMusicHubFetch,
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
/// The app support directory receives startup-timings.txt, containing only
/// fixed labels and millisecond values. Check its modification time against
/// the launch being measured, then delete it after collection. A crash during
/// replacement can leave startup-timings.new, which may also be deleted.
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

  StartupTimings({
    required int Function() now,
    required void Function(String) emit,
    Future<void> Function(String)? save,
  }) : this._(now, emit, save);

  StartupTimings._(this._now, this._emit, this._save) : _start = _now();

  static const enabled = bool.fromEnvironment('PLEZY_STARTUP_TIMINGS');
  static final instance = StartupTimings(now: _monotonicMilliseconds, emit: (_) {}, save: _saveTimings);
  static Future<void> _saveTimings(String contents) async {
    final directory = await getApplicationSupportDirectory();
    await writeSnapshot(directory, contents);
  }

  /// Writes only the generated timing snapshot into the supplied directory.
  static Future<void> writeSnapshot(Directory directory, String contents) async {
    await directory.create(recursive: true);
    final target = File(p.join(directory.path, 'startup-timings.txt'));
    final staging = File(p.join(directory.path, 'startup-timings.new'));
    try {
      await staging.writeAsString(contents, flush: true);
      await staging.rename(target.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }

  static void start() {
    // Fallback for launches that fail before the first app frame.
    instance._fallbackTimer ??= Timer(const Duration(seconds: 30), () => unawaited(instance.flush()));
  }

  static final _clock = Stopwatch()..start();
  static int _monotonicMilliseconds() => _clock.elapsedMilliseconds;

  final int Function() _now;
  final void Function(String) _emit;
  final Future<void> Function(String)? _save;
  final int _start;
  final _seen = <StartupTimingEvent>{};
  final _lines = <String>[];
  Timer? _flushTimer;
  Timer? _fallbackTimer;
  bool _appReady = false;
  bool _flushed = false;
  bool _homeHubStagesClaimed = false;
  Future<void> _writes = Future<void>.value();

  /// Select one Home fanout for the detailed Plex stages. Later refreshes must
  /// not fill in stages missing from the selected attempt.
  bool claimHomeHubStages() {
    if (_homeHubStagesClaimed) return false;
    _homeHubStagesClaimed = true;
    return true;
  }

  /// Writes a bounded snapshot after a quiet period, outside the startup gate.
  /// Failures are deliberately ignored and never include paths or exception text.
  Future<void> flush() {
    _flushed = true;
    _flushTimer?.cancel();
    _flushTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    final save = _save;
    if (save == null || _lines.isEmpty) return _writes;
    final contents = '${_lines.join('\n')}\n';
    _writes = _writes.then((_) async {
      try {
        await save(contents);
      } catch (_) {
        // Diagnostics must never affect startup.
      }
    });
    return _writes;
  }

  int now() => _now();

  /// Each event is emitted at most once per recorder lifetime.
  void mark(StartupTimingEvent event, {int? startedAt, int? durationMs}) {
    if (!_seen.add(event)) return;
    final end = _now();
    final line =
        '${event.name} elapsed_ms=${end - _start}'
        '${durationMs != null
            ? ' duration_ms=$durationMs'
            : startedAt == null
            ? ''
            : ' duration_ms=${end - startedAt}'}';
    _lines.add(line);
    _emit(line);
    if (event == StartupTimingEvent.appFrame) _appReady = true;
    if (_save != null && (_appReady || _flushed)) {
      _flushTimer?.cancel();
      _flushTimer = Timer(const Duration(seconds: 2), () => unawaited(flush()));
    }
  }
}
