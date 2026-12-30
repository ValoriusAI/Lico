import 'dart:async';
import 'dart:io';

import 'package:licoup/src/contracts/agent_dispatch_lane.dart';
import 'package:licoup/src/contracts/client_memory_diagnostics.dart';

/// Only explicit facts cross into the journal. Resume alone is not a cache hit.
Iterable<ClientMemoryDiagnosticObservation> continuityDiagnostics(
  AgentContinuityReceipt receipt,
  ClientMemoryDiagnosticSurface surface,
) sync* {
  for (final event in [
    if (receipt.rotated) ClientMemoryDiagnosticEvent.sessionRotated,
    if (receipt.cacheHit) ClientMemoryDiagnosticEvent.cacheHit,
    if (receipt.standbyHit) ClientMemoryDiagnosticEvent.standbyHit,
    if (receipt.preCompacted) ClientMemoryDiagnosticEvent.preCompacted,
  ]) {
    yield ClientMemoryDiagnosticObservation(event: event, surface: surface);
  }
}

const int clientMemoryDiagnosticRssStepBytes = 32 * 1024 * 1024;

/// Persists RSS and live-turn counts while a conversation is open.
///
/// Writes on open, close, live-turn edges, and when RSS steps by 32 MiB.
/// It does not start a periodic timer, so widget tests can dispose the
/// tree without a leftover sampler.
final class ClientMemoryDiagnosticJournal {
  ClientMemoryDiagnosticJournal({
    required ClientMemoryDiagnosticSink sink,
    int Function()? rssBytes,
    DateTime Function()? now,
    int Function()? maxRssBytes,
  }) : _sink = sink,
       _rssBytes = rssBytes ?? _currentRss,
       _now = now ?? DateTime.now,
       _maxRssBytes = maxRssBytes ?? _currentMaxRss;

  final ClientMemoryDiagnosticSink _sink;
  final int Function() _rssBytes;
  final DateTime Function() _now;
  final int Function() _maxRssBytes;

  ClientMemoryDiagnosticObservation? _latest;
  int _lastWrittenRssBytes = 0;
  bool _disposed = false;

  bool get isSampling =>
      _latest != null &&
      _latest!.event != ClientMemoryDiagnosticEvent.conversationClosed;

  void observe(ClientMemoryDiagnosticObservation observation) {
    if (_disposed) return;
    switch (observation.event) {
      case ClientMemoryDiagnosticEvent.standbyRequested:
      case ClientMemoryDiagnosticEvent.sessionRotated:
      case ClientMemoryDiagnosticEvent.cacheHit:
      case ClientMemoryDiagnosticEvent.standbyHit:
      case ClientMemoryDiagnosticEvent.preCompacted:
        // Out-of-band diagnostics must not reopen sampling or reset the RSS step.
        _write(observation, updateBaseline: false);
      case ClientMemoryDiagnosticEvent.conversationOpened:
      case ClientMemoryDiagnosticEvent.liveTurnOpened:
      case ClientMemoryDiagnosticEvent.liveTurnClosed:
      case ClientMemoryDiagnosticEvent.conversationClosed:
        _latest = observation;
        _write(observation);
      case ClientMemoryDiagnosticEvent.sample:
        _latest = observation;
        _writeIfRssStepped(observation);
    }
  }

  void dispose() {
    _disposed = true;
  }

  void _writeIfRssStepped(ClientMemoryDiagnosticObservation observation) {
    final rss = _rssBytes();
    if (_lastWrittenRssBytes == 0) {
      _write(observation, rss: rss);
      return;
    }
    final delta = rss - _lastWrittenRssBytes;
    if (delta >= clientMemoryDiagnosticRssStepBytes ||
        delta <= -clientMemoryDiagnosticRssStepBytes) {
      _write(observation, rss: rss);
    }
  }

  void _write(
    ClientMemoryDiagnosticObservation observation, {
    int? rss,
    bool updateBaseline = true,
  }) {
    rss ??= _rssBytes();
    if (updateBaseline) _lastWrittenRssBytes = rss;
    unawaited(
      _sink
          .record(
            ClientMemoryDiagnosticRecord(
              event: observation.event,
              createdAt: _now().toUtc(),
              surface: observation.surface,
              rssBytes: rss,
              maxRssBytes: _maxRssBytes(),
              eventCount: observation.eventCount,
              loadedEventCount: observation.loadedEventCount,
              liveTurnCount: observation.liveTurnCount,
              livePartCount: observation.livePartCount,
              liveMessageCount: observation.liveMessageCount,
              cachedConversationCount: observation.cachedConversationCount,
            ),
          )
          .catchError((Object _) {}),
    );
  }
}

int _currentRss() {
  try {
    return ProcessInfo.currentRss;
  } catch (_) {
    return 0;
  }
}

int _currentMaxRss() {
  try {
    return ProcessInfo.maxRss;
  } catch (_) {
    return 0;
  }
}
