import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:touchingsounds/api.dart';
import 'package:touchingsounds/cover.dart';
import 'package:touchingsounds/store.dart';
import 'package:touchingsounds/wizard.dart';

import 'helpers.dart';

void main() {
  testWidgets('plays a station on the speaker', (t) async {
    final server = FakeServer();
    await open(t, server);
    await tap(t, find.text('Favorites'));
    await tap(t, find.text('Station 8'));
    expect(server.calls.where((c) => c.startsWith('POST')), contains('POST /api/play'));
    await close(t);
  });
  testWidgets('plays on this device, without the speaker buttons', (t) async {
    final radio = FakeRadio(), server = FakeServer();
    final s = await open(t, server, device: kPhone, radio: radio);
    expect(find.text('Pick a station'), findsOneWidget);
    expect(find.text('Source'.toUpperCase()), findsNothing);
    await tap(t, find.text('Favorites'));
    await tap(t, find.text('Station 8'));
    expect(radio.station?.name, 'Station 8');
    expect(server.calls, isNot(contains('POST /api/play')));
    expect(s.phoneName, 'This tablet');
    await close(t);
  });
  testWidgets('clears a preset only on the second tap', (t) async {
    final server = FakeServer();
    await open(t, server);
    await tap(t, find.text('Edit'));
    await tap(t, find.byWidgetPredicate((w) => w is Text && w.data == '4'));
    bool cleared() => server.calls.any((c) => c.startsWith('DELETE'));
    expect(cleared(), isFalse);
    await tap(t, find.text('Clear?'));
    expect(cleared(), isTrue);
    await close(t);
  });
  testWidgets('an empty preset asks for a station and saves it', (t) async {
    final server = FakeServer();
    await open(t, server, size: const Size(412, 915));
    await tap(t, find.text('Empty'));
    expect(find.text('Choose a station for preset 2'), findsOneWidget);
    await tap(t, find.text('Favorites'));
    await tap(t, find.text('Station 8'));
    expect(server.calls.any((c) => c.contains('/api/presets/2')), isTrue, reason: '${server.calls}');
    await close(t);
  });
  testWidgets('saves an alarm', (t) async {
    final server = FakeServer()..answers['GET /api/alarms'] = []..answers['POST /api/alarms'] = {'id': 'a2', 'next': null};
    await open(t, server);
    await tap(t, find.byTooltip('Alarms'));
    await tap(t, find.text('New alarm'));
    await tap(t, find.text('Mo'));
    await tap(t, find.text('Save'));
    final b = server.bodies['POST /api/alarms'];
    expect(b['days'], [1, 2, 3, 4]);
    expect(b['time'], '07:00');
    expect(b['tz'], 'Europe/Istanbul');
    await close(t);
  });
  testWidgets('Restart now needs a second tap', (t) async {
    final server = FakeServer();
    final s = await open(t, server);
    openWizard(t.element(find.byType(Scaffold).first), s); await settle(t);
    await tap(t, find.text('Settings'));
    await tap(t, find.text('Restart now'));
    expect(server.calls, isNot(contains('POST /api/maintenance/restart')));
    await tap(t, find.textContaining('Tap again'));
    expect(server.calls, contains('POST /api/maintenance/restart'));
    await close(t);
  });
  testWidgets('back goes to the player first', (t) async {
    await open(t, FakeServer(), size: const Size(412, 915));
    await tap(t, find.text('Recent'));
    expect(find.text('Clear history'), findsOneWidget);
    await t.binding.handlePopRoute(); await settle(t);
    expect(find.text('PRESETS'), findsOneWidget);
    await close(t);
  });

  test('knows a Cloudflare sign-in from another answer', () {
    http.Response r(int code, String to) => http.Response('', code, headers: {'location': to}, isRedirect: code == 302);
    expect(Api.wantsSignIn(r(302, 'https://x.cloudflareaccess.com/cdn-cgi/access/login/y')), isTrue);
    expect(Api.wantsSignIn(r(302, 'https://elsewhere.example/')), isFalse);
    expect(Api.wantsSignIn(r(200, '')), isFalse);
  });
  test('Wi-Fi details survive XML', () {
    expect(speakerXml('A&B "x"', "p'<9>word"),
        '<addWirelessProfile timeout="30"><profile ssid="A&amp;B &quot;x&quot;" password="p&apos;&lt;9&gt;word" securityType="wpa_or_wpa2"></profile></addWirelessProfile>');
  });
  testWidgets('a picture reaches whoever asked for it first', (t) async {
    final png = File('assets/icon.png').readAsBytesSync();
    final s = Store(Api(MockClient((_) async => http.Response.bytes(png, 200))), polls: false);
    final p = await t.runAsync(() => s.pictures.load('https://x.example/a.png').timeout(const Duration(seconds: 10)));
    expect(p?.bytes.length, png.length);
  });
  test('cover names and links', () {
    const v = Song('Şarkı / Song?', 'Ünlü', 'c', 'Power FM', '');
    expect(coverName(v), isNot(contains('/')));
    expect(bigCover('https://x/400x400/a.jpg'), 'https://x/1000x1000/a.jpg');
    expect(shareText(v), contains('on Power FM'));
  });
}
