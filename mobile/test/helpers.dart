import 'dart:convert';

import 'package:flutter/material.dart' hide Radio;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:touchingsounds/api.dart';
import 'package:touchingsounds/main.dart';
import 'package:touchingsounds/radio.dart';
import 'package:touchingsounds/store.dart';

/// Stands in for the sound; notes what it was asked to do.
class FakeRadio extends Fake implements Radio {
  @override Station? station;
  @override bool wantPlay = false;
  @override String note = '';
  @override bool muted = false;
  @override void Function()? onChanged;
  @override void Function(String msg)? onWontPlay;
  @override bool get reconnecting => false;
  @override bool get paused => !wantPlay;
  @override bool get buffering => false;
  @override Future<void> start(Station st, {Future<dynamic>? saved}) async { station = st; wantPlay = true; onChanged?.call(); }
  @override Future<void> play() async { wantPlay = true; onChanged?.call(); }
  @override Future<void> pause() async { wantPlay = false; onChanged?.call(); }
  @override Future<void> stop() async { wantPlay = false; station = null; onChanged?.call(); }
  @override Future<void> toggleMute() async { muted = !muted; onChanged?.call(); }
  @override Future<void> nowPlaying(Map? song) async {}
}

const longName = 'Radyo Voyage International Relaxing World Music From Istanbul';
Map<String, dynamic> station(int i, [String? name]) => {'id': 's$i', 'name': name ?? 'Station $i', 'url': 'http://radio.example/$i',
  'favicon': '', 'country': 'Türkiye', 'tags': 'pop,hits', 'codec': 'AAC', 'bitrate': 128};

/// The server, with answers a test can change.
class FakeServer {
  final calls = <String>[];
  final bodies = <String, dynamic>{};
  late final answers = <String, dynamic>{
    'GET /api/version': {'version': '1.15.0', 'commit': 'test'},
    'GET /api/devices': [
      {'id': '198.51.100.3', 'name': 'Living Room', 'type': 'SoundTouch 20', 'online': true, 'primary': true},
      {'id': '198.51.100.4', 'name': 'Office with a very long speaker name', 'type': 'SoundTouch 20', 'online': false, 'primary': false}],
    'GET /api/status': {'source': 'LOCAL_INTERNET_RADIO', 'playStatus': 'PLAY_STATE', 'track': '', 'artist': '', 'album': '', 'stationName': longName,
      'art': '', 'volume': '34', 'muted': 'false', 'sleep': null, 'alarm': null,
      'song': {'title': 'A Rather Long Song Title (Extended Festival Remix) [Live]', 'artist': 'Somebody & Somebody Else feat. A Third', 'cover': ''}},
    'GET /api/presets': [{...station(1, longName), 'id': 1, 'source': 'LOCAL_INTERNET_RADIO'}, {...station(4), 'id': 4, 'source': 'LOCAL_INTERNET_RADIO'}],
    'GET /api/favorites': [for (var i = 1; i < 9; i++) station(i, i == 1 ? longName : null)],
    'GET /api/history': [station(2), station(3)],
    'GET /api/sources': [{'source': 'AUX', 'account': 'AUX', 'status': 'READY'}, {'source': 'SPOTIFY', 'account': 'x', 'status': 'READY'},
      {'source': 'BLUETOOTH', 'account': '', 'status': 'READY'}],
    'GET /api/alarms': [{'id': 'a1', 'time': '07:15', 'days': [0, 1, 2, 3, 4], 'volume': 30, 'enabled': true, 'station': station(1, longName),
      'next': 1798431300, 'last': {'at': 1798344900, 'ok': false, 'msg': "The speaker didn't answer, so nothing played"}, 'ringing': false}],
    'GET /api/maintenance': {'enabled': true, 'time': '04:00', 'tz': 'UTC', 'next': 1798431300, 'last': {'at': 1798344900, 'ok': true, 'msg': 'Back after 74 seconds'},
      'running': false, 'step': '', 'auto': true, 'autos': [{'at': 1798344900}]},
    'GET /api/arrival': {'on_arrive': true, 'off_leave': true, 'place': 'home', 'volume': 20, 'leave_after': 10, 'quiet_from': '23:00', 'quiet_to': '08:00',
      'station': null, 'last': {'at': 1798344900, 'ok': true, 'msg': 'You arrived: played Test FM'}, 'running': false,
      'places': [{'id': 'home', 'name': 'Home'}, {'id': 'office', 'name': 'Office'}], 'presence': {'ok': true, 'at': 1798344900, 'place': 'home'}},
    'GET /api/setup/discover': {'speakers': [{'host': '198.51.100.5', 'deviceID': 'X', 'name': 'Bose SoundTouch 9F21', 'type': 'SoundTouch 20', 'known': false, 'connection': 'ethernet', 'wifi': ''}]},
    'GET /api/setup/wifi/networks': {'current': 'Example Wi-Fi', 'networks': [{'ssid': 'Example Wi-Fi', 'secure': true, 'security': 'wpa_or_wpa2', 'signal': -50}, {'ssid': 'Open', 'secure': false, 'signal': -80}]},
  };

  Api api() => Api(MockClient((q) async {
        final key = '${q.method} ${q.url.path}';
        calls.add(key);
        if (q.body.isNotEmpty) bodies[key] = jsonDecode(q.body);
        final a = answers[key];
        if (a is http.Response) return a;
        if (a == null && q.method == 'GET') return http.Response('{"detail":"none"}', 404);
        return http.Response.bytes(utf8.encode(jsonEncode(a ?? {})), 200, headers: {'content-type': 'application/json'});
      }));
}

/// The whole app on a screen of [size], with the fake server and sound.
Future<Store> open(WidgetTester t, FakeServer server, {Size size = const Size(1280, 800), double text = 1, String device = '', FakeRadio? radio}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(() { t.view.reset(); t.platformDispatcher.clearAllTestValues(); });
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('touchingsounds/native'), (c) async => switch (c.method) {
        'timeZone' => 'Europe/Istanbul', 'cookies' => '', 'volume' => 40, 'speakerPost' => 200, _ => true });
  SharedPreferences.setMockInitialValues({if (device.isNotEmpty) 'device': device});
  final s = Store(server.api(), polls: false);
  await t.pumpWidget(TouchingSounds(s));
  await s.start(radio ?? FakeRadio(), await SharedPreferences.getInstance(), isTablet: size.shortestSide >= 600);
  await settle(t);
  return s;
}

/// Enough for answers and transitions; the app always has something moving.
Future<void> settle(WidgetTester t) async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 120)); } }
Future<void> tap(WidgetTester t, Finder f) async {
  expect(f, findsWidgets);
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first, warnIfMissed: true);
  await settle(t);
}
/// Lets the last message disappear and takes the app off the screen.
Future<void> close(WidgetTester t) async { await t.pump(const Duration(seconds: 4)); await t.pumpWidget(const SizedBox()); await t.pump(const Duration(seconds: 1)); }
