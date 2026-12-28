import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:touchingsounds/cover.dart';
import 'package:touchingsounds/sheets.dart';
import 'package:touchingsounds/wizard.dart';

import 'helpers.dart';

/// Every screen on every size: a test fails when anything doesn't fit.
void main() {
  for (final (name, size) in [('small phone', const Size(360, 640)), ('phone', const Size(412, 915)), ('phone on its side', const Size(915, 412)),
      ('tablet upright', const Size(800, 1280)), ('tablet', const Size(1280, 800))]) {
    for (final text in [1.0, 1.5]) {
      group('$name, text x$text', () {
        final wide = size.width >= 900;
        testWidgets('player and library', (t) async {
          final s = await open(t, FakeServer(), size: size, text: text);
          for (final x in ['Search', 'Favorites', 'Recent']) { await tap(t, find.text(x)); }
          s.startAssign(2); await settle(t);
          if (!wide) await tap(t, find.text('Player'));
          s.editPresets(true); s.armPreset(1); await settle(t);
          await close(t);
        });
        testWidgets('player while the speaker is away', (t) async {
          final server = FakeServer()..answers.remove('GET /api/status');
          await open(t, server, size: size, text: text);
          expect(find.text('Living Room is unreachable'), findsOneWidget);
          await close(t);
        });
        testWidgets('sheets', (t) async {
          final s = await open(t, FakeServer(), size: size, text: text);
          BuildContext ctx() => t.element(find.byType(Scaffold).first);
          showPresetSheet(ctx(), s, s.favorites.first); await settle(t);
          await tap(t, find.text('Cancel'));
          showSleepSheet(ctx(), s); await settle(t);
          await tap(t, find.text('Cancel'));
          showAlarmSheet(ctx(), s); await settle(t);
          await tap(t, find.text('07:15'));
          expect(find.text('Change alarm'), findsOneWidget);
          await tap(t, find.text('Cancel'));
          await tap(t, find.text('Close'));
          await close(t);
        });
        testWidgets('cover', (t) async {
          final s = await open(t, FakeServer(), size: size, text: text);
          openCover(t.element(find.byType(Scaffold).first), s); await settle(t);
          expect(find.text('WhatsApp'), findsOneWidget);
          await close(t);
        });
        testWidgets('speaker settings', (t) async {
          final s = await open(t, FakeServer(), size: size, text: text);
          openWizard(t.element(find.byType(Scaffold).first), s); await settle(t);
          await tap(t, find.text('SoundTouch 20 · offline'));
          expect(find.text('Restart every night'), findsOneWidget);
          expect(find.text('Play when I arrive'), findsOneWidget);
          await tap(t, find.text('Remove from the app'));
          await tap(t, find.text('Cancel'));
          await close(t);
        });
        testWidgets('adding a speaker', (t) async {
          final server = FakeServer()
            ..answers['POST /api/setup/wifi/join'] = {'joined': true, 'ip': '198.51.100.5'}
            ..answers['POST /api/setup/add'] = {'id': 'j1', 'host': '198.51.100.5', 'name': 'Bose SoundTouch 9F21', 'wifi': 'Example Wi-Fi', 'state': 'running',
              'steps': [{'label': 'Redirect', 'state': 'active', 'detail': ''}]}
            ..answers['GET /api/setup/jobs/j1'] = {'id': 'j1', 'host': '198.51.100.5', 'name': 'Bose SoundTouch 9F21', 'wifi': 'Example Wi-Fi', 'state': 'done',
              'steps': [{'label': 'Redirect', 'state': 'done', 'detail': 'It restarted once'}]}
            ..answers['POST /api/setup/finish'] = {'name': 'Kitchen', 'type': 'SoundTouch 20', 'playing': 'Power FM', 'copied': 6}
            ..answers['POST /api/setup/test'] = {'source': 'STANDBY', 'playStatus': ''};
          final s = await open(t, server, size: size, text: text);
          openWizard(t.element(find.byType(Scaffold).first), s, find: true); await settle(t);
          await tap(t, find.text('No cable: use setup mode'));
          for (final m in ['SoundTouch 10', 'SoundTouch 300 soundbar', 'Link Adapter', 'Other…', 'SoundTouch 20']) { await tap(t, find.text(m)); }
          await tap(t, find.text('The light is amber'));
          await t.enterText(find.byType(TextField).at(wide ? 1 : 0), 'Home'); await settle(t);
          await tap(t, find.text("I'm on the speaker's Wi-Fi"));
          await tap(t, find.text('Connect it'));
          await tap(t, find.text('Find the speaker'));
          await tap(t, find.text('Set up'));
          await tap(t, find.text('Example Wi-Fi'));
          await t.enterText(find.byType(TextField).at(wide ? 1 : 0), 'a test password'); await settle(t);
          await tap(t, find.text('Connect the speaker'));
          expect(server.bodies['POST /api/setup/wifi/join']['ssid'], 'Example Wi-Fi');
          await t.pump(const Duration(seconds: 4)); await settle(t);
          await tap(t, find.text('Kitchen').last);
          await tap(t, find.text('Continue'));
          expect(server.bodies['POST /api/setup/finish'], {'host': '198.51.100.5', 'name': 'Kitchen', 'copy_presets_from': '198.51.100.3'});
          await tap(t, find.text('No, nothing yet'));
          expect(find.textContaining('The speaker reports "STANDBY"'), findsOneWidget);
          await tap(t, find.text('Yes, I hear it'));
          expect(find.text('Kitchen is ready'), findsOneWidget);
          await close(t);
        });
      });
    }
  }
}
