import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'native.dart';

/// Address of the server, given at build time (tools/build-android.ps1): the repo is public.
const kServer = String.fromEnvironment('TS_SERVER', defaultValue: 'http://localhost:18000');
const kAppVersion = String.fromEnvironment('TS_VERSION', defaultValue: 'dev');

class Station {
  String id;
  final String name, url, favicon, country, tags, codec, homepage;
  final int bitrate;
  Station({this.id = '', required this.name, required this.url, this.favicon = '',
      this.country = '', this.tags = '', this.codec = '', this.bitrate = 0, this.homepage = ''});

  static String _s(dynamic v) => v?.toString() ?? '';
  factory Station.from(Map m) => Station(
        id: _s(m['id']), name: _s(m['name']), url: _s(m['url']), favicon: _s(m['favicon']),
        country: _s(m['country']), tags: _s(m['tags']), codec: _s(m['codec']),
        bitrate: (m['bitrate'] as num?)?.toInt() ?? 0, homepage: _s(m['homepage']));
  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'url': url, 'favicon': favicon, 'country': country,
        'tags': tags, 'codec': codec, 'bitrate': bitrate, 'homepage': homepage,
      };
  Map<String, dynamic> get brief => {'name': name, 'url': url, 'favicon': favicon};

  /// Country, codec and tags; empty when nothing is known.
  String get meta => [
        country,
        [codec, if (bitrate > 0) '${bitrate}k'].where((x) => x.isNotEmpty).join(' '),
        tags,
      ].where((x) => x.isNotEmpty).join(' · ');
}

class Preset {
  final int id;
  final String name, source, url, favicon;
  Preset(Map m)
      : id = int.tryParse('${m['id']}') ?? 0, name = '${m['name'] ?? ''}',
        source = '${m['source'] ?? ''}', url = '${m['url'] ?? ''}', favicon = '${m['favicon'] ?? ''}';
  Station get station => Station(name: name, url: url, favicon: favicon);
}

class Device {
  final String id, name, type;
  final bool online, primary;
  Device(Map m)
      : id = '${m['id']}', name = '${m['name'] ?? m['id']}', type = '${m['type'] ?? ''}',
        online = m['online'] == true, primary = m['primary'] == true;
}

/// Talks to the TouchingSounds server. The public address sits behind a Cloudflare
/// sign-in, whose cookie comes from the sign-in page (login.dart).
class Api {
  final http.Client _http;
  Api([http.Client? client])
      : _http = client ?? IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 12));

  String cookie = '';
  String device = '';                       // host of the chosen speaker, '' for this device
  Object? lastFail;                         // HTTP status, or 'server'
  VoidCallback? onSignIn;                   // the sign-in is missing or has expired
  void Function(String msg)? onError;

  Future<void> loadCookie() async => cookie = await Native.cookies(kServer);
  Map<String, String> get headers => cookie.isEmpty ? {} : {'Cookie': cookie};
  static Uri uri(String path) => Uri.parse('$kServer$path');

  static bool wantsSignIn(http.BaseResponse r) =>
      (r.isRedirect || r.statusCode == 302 || r.statusCode == 303) &&
      (r.headers['location'] ?? '').contains(RegExp(r'cloudflareaccess\.com|/cdn-cgi/access/'));

  Future<http.Response> _send(String method, String path, Object? body, Duration timeout,
      {String? forDevice}) async {
    final q = http.Request(method, uri(path))
      ..followRedirects = false
      ..headers.addAll(headers);
    final d = forDevice ?? device;
    if (d.isNotEmpty) q.headers['X-TS-Device'] = d;
    if (body != null) {
      q.headers['Content-Type'] = 'application/json';
      q.body = jsonEncode(body);
    }
    return http.Response.fromStream(await _http.send(q).timeout(timeout)).timeout(timeout);
  }

  /// The decoded answer, or null when it failed (told through [onError] unless [quiet]).
  Future<dynamic> call(String method, String path,
      {Object? body, bool quiet = false, Duration timeout = const Duration(seconds: 90)}) async {
    try {
      final r = await _send(method, path, body, timeout);
      if (wantsSignIn(r)) {
        lastFail = 'signin';
        onSignIn?.call();
        return null;
      }
      final text = utf8.decode(r.bodyBytes, allowMalformed: true);
      if (r.statusCode < 200 || r.statusCode > 299) {
        lastFail = r.statusCode;
        var detail = 'Error ${r.statusCode}';
        try {
          final d = jsonDecode(text)['detail'];
          if (d is String && d.isNotEmpty) detail = d;
        } catch (_) {}
        if (!quiet) onError?.call(detail);
        return null;
      }
      return jsonDecode(text);
    } catch (e) {
      lastFail = 'server';
      if (!quiet) onError?.call('Server unreachable');
      return null;
    }
  }

  Future<dynamic> get(String path, {bool quiet = false, Duration timeout = const Duration(seconds: 60)}) =>
      call('GET', path, quiet: quiet, timeout: timeout);
  Future<dynamic> post(String path, [Object? body, bool quiet = false]) =>
      call('POST', path, body: body, quiet: quiet);
  Future<dynamic> put(String path, Object body) => call('PUT', path, body: body);
  Future<dynamic> delete(String path) => call('DELETE', path);

  /// A picture through the server (logos and covers), or null.
  Future<Uint8List?> picture(String url) async {
    try {
      final r = await _send('GET', '/api/art?url=${Uri.encodeQueryComponent(url)}', null,
          const Duration(seconds: 12), forDevice: '');
      return r.statusCode == 200 && r.bodyBytes.isNotEmpty ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }
}
