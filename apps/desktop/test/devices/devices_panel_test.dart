import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/devices/devices_controller.dart';
import 'package:licoup/src/backend/features/devices/devices_service.dart';
import 'package:licoup/src/composition/features/devices/devices_feature_composition.dart';
import 'package:licoup/src/contracts/agent_command_runner.dart';
import 'package:licoup/src/contracts/devices/station_probe_models.dart';
import 'package:licoup/src/frontend/features/devices/ui/devices_cards.dart';
import 'package:licoup/src/frontend/features/devices/ui/devices_panel.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'support/fake_devices_cli.dart';

void main() {
  late FakeDevicesCli cli;
  late FakeDevicesNoticeRepository notice;
  late List<String> clipboard;

  Future<DevicesController> pumpPanel(
    WidgetTester tester, {
    AgentCommandRunner? runner,
    StationProbeGateway? stationProbe,
  }) async {
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = DevicesController(
      service: DevicesService(runner: runner ?? cli),
      stationProbe: stationProbe,
      noticeRepository: notice,
      writeClipboard: (text) async {
        clipboard.add(text);
        return true;
      },
      // Progress re-reads are covered by the controller test.
      createTimer: (_, _) => _InertTimer(),
      newIntentId: () => 'intent-1',
    );
    final feature = DevicesFeatureComposition(controller);
    addTearDown(() async {
      await feature.dispose();
      controller.dispose();
    });
    await controller.loadNoticeAcknowledgement();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: LicoStrings.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildLicoTheme(platformBrightness: Brightness.light),
        home: Scaffold(body: DevicesPanel(binding: feature.binding)),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  setUp(() {
    cli = FakeDevicesCli();
    notice = FakeDevicesNoticeRepository();
    clipboard = [];
  });

  testWidgets(
    'step 1 shows only station URL, probes requirements, and step 2 asks only for required invitation',
    (tester) async {
      await pumpPanel(tester);
      expect(cli.callsOf('status'), 1);
      expect(find.byKey(const Key('devices-enroll-card')), findsOneWidget);
      expect(find.byKey(const Key('devices-pairing-card')), findsNothing);
      final stationField = tester.widget<TextField>(
        find.byKey(const Key('devices-enroll-station')),
      );
      expect(stationField.controller?.text, isEmpty);
      expect(stationField.decoration?.hintText, 'https://station.example.com');
      // Step 1 shows ONLY the station URL field — neither invitation nor CA.
      expect(find.byKey(const Key('devices-enroll-invitation')), findsNothing);
      expect(find.byKey(const Key('devices-enroll-ca')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('devices-enroll-station')),
        'https://station.example.test',
      );
      await tester.tap(find.byKey(const Key('devices-enroll-next')));
      await tester.pumpAndSettle();

      // Step 2 for a standard WebPKI station shows ONLY the invitation field.
      expect(
        find.byKey(const Key('devices-enroll-probed-station')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('devices-enroll-invitation')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('devices-enroll-ca')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('devices-enroll-invitation')),
        'btm1.synthetic',
      );
      await tester.tap(find.byKey(const Key('devices-enroll-submit')));
      await tester.pumpAndSettle();

      expect(
        cli.stdinPayloads.single['station'],
        'https://station.example.test',
      );
      expect(cli.stdinPayloads.single['ca'], isNull);
      expect(find.byKey(const Key('devices-enroll-card')), findsNothing);
      expect(find.byKey(const Key('devices-station-card')), findsOneWidget);
      expect(find.byKey(const Key('devices-pairing-card')), findsOneWidget);
      expect(find.text('Joined the station'), findsOneWidget);
    },
  );

  testWidgets(
    'a station with a private/self-signed TLS cert prompts for CA PEM on step 2 before invitation',
    (tester) async {
      final probe = _PrivateCaStationProbe();
      await pumpPanel(tester, stationProbe: probe);

      await tester.enterText(
        find.byKey(const Key('devices-enroll-station')),
        'https://lan-station.internal',
      );
      await tester.tap(find.byKey(const Key('devices-enroll-next')));
      await tester.pumpAndSettle();

      // Step 2 asks for the custom CA certificate first.
      expect(find.byKey(const Key('devices-enroll-ca')), findsOneWidget);
      expect(find.byKey(const Key('devices-enroll-invitation')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('devices-enroll-ca')),
        '-----BEGIN CERTIFICATE-----\nprivate-ca\n-----END CERTIFICATE-----',
      );
      await tester.tap(find.byKey(const Key('devices-enroll-verify-ca')));
      await tester.pumpAndSettle();

      // Once the CA verifies TLS, step 2 reveals the required invitation input.
      expect(
        find.byKey(const Key('devices-enroll-invitation')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('devices-enroll-invitation')),
        'btm1.private',
      );
      await tester.tap(find.byKey(const Key('devices-enroll-submit')));
      await tester.pumpAndSettle();

      expect(
        cli.stdinPayloads.single['station'],
        'https://lan-station.internal',
      );
      expect(
        cli.stdinPayloads.single['ca'],
        '-----BEGIN CERTIFICATE-----\nprivate-ca\n-----END CERTIFICATE-----',
      );
      expect(find.byKey(const Key('devices-station-card')), findsOneWidget);
    },
  );

  testWidgets('an invalid station shows the failure inline on step 1', (
    tester,
  ) async {
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const Key('devices-enroll-station')),
      'http://plain.example',
    );
    await tester.tap(find.byKey(const Key('devices-enroll-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devices-failure')), findsOneWidget);
    expect(find.byKey(const Key('devices-enroll-station')), findsOneWidget);
    expect(cli.callsOf('enroll'), 0);
  });

  testWidgets('the legacy pairing notice shows once and can be dismissed', (
    tester,
  ) async {
    cli.legacyPairingsDetected = true;
    await pumpPanel(tester);
    expect(find.byKey(const Key('devices-legacy-notice')), findsOneWidget);
    await tester.tap(find.byKey(const Key('devices-legacy-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devices-legacy-notice')), findsNothing);
    expect(notice.acknowledged, isTrue);
  });

  testWidgets('an acknowledged legacy notice stays hidden', (tester) async {
    cli.legacyPairingsDetected = true;
    notice.acknowledged = true;
    await pumpPanel(tester);
    expect(find.byKey(const Key('devices-legacy-notice')), findsNothing);
  });

  testWidgets('offering shows a copyable code and the pending pairing', (
    tester,
  ) async {
    cli.enrolled = true;
    await pumpPanel(tester);
    await tester.enterText(find.byKey(const Key('devices-pair-label')), 'Air');
    await tester.tap(find.byKey(const Key('devices-pair-offer')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('devices-pair-offered-code')), findsOneWidget);
    expect(find.text('code-pair-offer-1'), findsOneWidget);
    expect(find.text('Waiting for the other device'), findsOneWidget);

    await tester.tap(find.byKey(const Key('devices-pair-copy-code')));
    await tester.pumpAndSettle();
    expect(clipboard, ['code-pair-offer-1']);
    expect(find.text('Pairing code copied'), findsOneWidget);

    await tester.tap(
      find.byKey(const Key('devices-pairing-cancel-pair-offer-1')),
    );
    await tester.pumpAndSettle();
    expect(cli.callsOf('pair cancel'), 1);
    expect(find.byKey(const Key('devices-pair-offered-code')), findsNothing);
  });

  testWidgets('claiming a code shows the pairing waiting for confirmation', (
    tester,
  ) async {
    cli.enrolled = true;
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const Key('devices-pair-claim-code')),
      'lap1.code',
    );
    await tester.tap(find.byKey(const Key('devices-pair-claim')));
    await tester.pumpAndSettle();
    expect(cli.stdinPayloads.single['code'], 'lap1.code');
    expect(find.text('Waiting for confirmation'), findsOneWidget);
  });

  testWidgets('a failed claim surfaces its code', (tester) async {
    cli
      ..enrolled = true
      ..failures['pair claim'] = 'devices_pairing_code_invalid';
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const Key('devices-pair-claim-code')),
      'bad',
    );
    await tester.tap(find.byKey(const Key('devices-pair-claim')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devices-failure')), findsOneWidget);
    expect(find.text('devices_pairing_code_invalid'), findsWidgets);
  });

  testWidgets('enrolled without peers shows the empty peers state', (
    tester,
  ) async {
    cli.enrolled = true;
    await pumpPanel(tester);
    expect(find.byKey(const Key('devices-peers-empty')), findsOneWidget);
    expect(find.byKey(const Key('devices-message-card')), findsNothing);
  });

  testWidgets('a paired device receives a message and shows its results', (
    tester,
  ) async {
    cli
      ..enrolled = true
      ..answerMessagesImmediately = true
      ..peers.addAll([
        FakeDevicesCli.peer('peer-1', 'Studio'),
        FakeDevicesCli.peer('peer-2', 'Air'),
      ]);
    await pumpPanel(tester);
    expect(find.byKey(const Key('devices-message-card')), findsOneWidget);
    expect(find.byKey(const Key('devices-results-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('devices-peer-peer-2')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('devices-message-agent')),
      'codex',
    );
    await tester.enterText(
      find.byKey(const Key('devices-message-body')),
      'run the tests',
    );
    await tester.tap(find.byKey(const Key('devices-message-send')));
    await tester.pumpAndSettle();

    expect(
      cli.calls.firstWhere((call) => call.contains('send')),
      contains('peer-2'),
    );
    expect(cli.stdinPayloads.single['body'], 'run the tests');
    expect(find.byKey(const Key('devices-result-cmd-1')), findsOneWidget);
    expect(find.text('synthetic reply'), findsOneWidget);
  });

  testWidgets('outstanding messages are counted until their result arrives', (
    tester,
  ) async {
    cli
      ..enrolled = true
      ..peers.add(FakeDevicesCli.peer('peer-1', 'Studio'));
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const Key('devices-message-agent')),
      'codex',
    );
    await tester.enterText(find.byKey(const Key('devices-message-body')), 'hi');
    await tester.tap(find.byKey(const Key('devices-message-send')));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for 1 result'), findsOneWidget);
  });

  testWidgets('unpairing asks for confirmation', (tester) async {
    cli
      ..enrolled = true
      ..peers.add(FakeDevicesCli.peer('peer-1', 'Studio'));
    await pumpPanel(tester);
    await tester.tap(find.byKey(const Key('devices-peer-unpair-peer-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devices-unpair-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('devices-unpair-confirm-submit')));
    await tester.pumpAndSettle();
    expect(cli.callsOf('unpair'), 1);
    expect(find.byKey(const Key('devices-peers-empty')), findsOneWidget);
  });

  testWidgets(
    'subsequent refresh keeps enrollment card mounted without blanking',
    (tester) async {
      final gated = _GatedStatusDevicesCli();
      await pumpPanel(tester, runner: gated);
      expect(find.byType(DevicesEnrollCard), findsOneWidget);

      final gate = Completer<void>();
      gated.statusGate = gate;
      await tester.tap(find.byKey(const Key('devices-refresh')));
      await tester.pump();
      expect(find.byType(DevicesEnrollCard), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(DevicesEnrollCard), findsOneWidget);
    },
  );
}

final class _GatedStatusDevicesCli implements AgentCommandRunner {
  final FakeDevicesCli _inner = FakeDevicesCli();
  Completer<void>? statusGate;

  @override
  Future<Map<String, dynamic>> runCli(List<String> args) async {
    if (args.contains('status') && statusGate != null) {
      await statusGate!.future;
    }
    return _inner.runCli(args);
  }

  @override
  Future<Map<String, dynamic>> runCliWithStdin(
    List<String> args,
    String stdinText,
  ) => _inner.runCliWithStdin(args, stdinText);

  @override
  Stream<Map<String, dynamic>> streamCliJsonLines(List<String> args) =>
      _inner.streamCliJsonLines(args);

  @override
  Stream<Map<String, dynamic>> streamCliJsonLinesWithStdin(
    List<String> args,
    String stdinText,
  ) => _inner.streamCliJsonLinesWithStdin(args, stdinText);
}

final class _PrivateCaStationProbe implements StationProbeGateway {
  @override
  Future<StationProbeResult> probe({
    required String stationUrl,
    String? caPem,
  }) async {
    if (caPem == null || caPem.trim().isEmpty) {
      return const StationProbeResult(
        kind: StationProbeOutcomeKind.customCaRequired,
        stationUrl: 'https://lan-station.internal',
        requiresCustomCa: true,
      );
    }
    return const StationProbeResult(
      kind: StationProbeOutcomeKind.ready,
      stationUrl: 'https://lan-station.internal',
      requiresInvitation: true,
      requiresCustomCa: true,
      customCaVerified: true,
    );
  }
}

final class _InertTimer implements Timer {
  @override
  bool get isActive => false;

  @override
  int get tick => 0;

  @override
  void cancel() {}
}
