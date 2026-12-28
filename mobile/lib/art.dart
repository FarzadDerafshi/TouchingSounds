import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'theme.dart';

/// A loaded logo or cover, with the plate and tint the player uses.
class Picture {
  final Uint8List bytes;
  final bool svg;
  final File? file;
  final Color plate;
  final Color? tint;
  final bool small, padded;
  final double width;
  Picture(this.bytes, this.svg, this.file,
      {this.plate = const Color(0xFFECECEF), this.tint, this.small = false, this.padded = true, this.width = 0});

  Widget widget({BoxFit fit = BoxFit.contain}) => svg
      ? SvgPicture.memory(bytes, fit: fit, errorBuilder: (_, _, _) => const SizedBox())
      : Image.memory(bytes, fit: fit, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox());
}

/// Reads a 40x40 copy: an opaque, even background becomes the plate, the clearly
/// coloured pixels the tint (analyseLogo in the web app).
({Color plate, Color? tint, bool padded}) analysePixels(ByteData d) {
  const n = 40;
  List<int> px(int x, int y) => [for (var k = 0; k < 4; k++) d.getUint8((y * n + x) * 4 + k)];
  var plate = const Color(0xFFECECEF);
  var padded = true;
  final corners = [px(1, 1), px(n - 2, 1), px(1, n - 2), px(n - 2, n - 2)];
  int spread(int k) {
    final v = corners.map((p) => p[k]);
    return v.reduce((a, b) => a > b ? a : b) - v.reduce((a, b) => a < b ? a : b);
  }
  if (corners.every((p) => p[3] > 240) && spread(0) < 40 && spread(1) < 40 && spread(2) < 40) {
    int avg(int k) => (corners.fold(0, (t, p) => t + p[k]) / 4).round();
    plate = Color.fromARGB(255, avg(0), avg(1), avg(2));
    padded = false;
  }
  double r = 0, g = 0, b = 0, w = 0;
  var count = 0;
  for (var i = 0; i < n * n * 4; i += 4) {
    if (d.getUint8(i + 3) < 200) continue;
    final p = [d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2)];
    final mx = p.reduce((a, b) => a > b ? a : b), mn = p.reduce((a, b) => a < b ? a : b);
    final sat = mx == 0 ? 0.0 : (mx - mn) / mx;
    if (sat < .3 || mx < 60) continue;
    r += p[0] * sat; g += p[1] * sat; b += p[2] * sat; w += sat;
    count++;
  }
  Color? tint;
  if (count > n * n * .03) {
    tint = Color.fromARGB(255, (r / w).round(), (g / w).round(), (b / w).round());
    if (padded) plate = Color.lerp(const Color(0xFFF1F1F3), tint, .08)!;
  }
  return (plate: plate, tint: tint, padded: padded);
}

/// Pictures by address, kept in memory and for a week on disk.
class Pictures {
  final Api api;
  Pictures(this.api);
  final _ready = <String, Picture>{};
  final _loading = <String, Future<Picture?>>{};
  final _failed = <String, DateTime>{};

  Picture? cached(String url) => _ready[url];

  Future<Picture?> load(String url) {
    if (url.isEmpty) return Future.value();
    final have = _ready[url];
    if (have != null) return Future.value(have);
    final f = _failed[url];
    if (f != null && DateTime.now().difference(f).inMinutes < 2) return Future.value();
    return _loading[url] ??= _load(url).whenComplete(() { _loading.remove(url); });   // braces: returning it would wait for itself
  }

  static String fileName(String url) {
    var a = 0x811c9dc5, b = 0x01000193;       // two FNV hashes: plenty for a cache
    for (final c in url.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xffffffff;
      b = ((b + c) * 0x01000193 ^ (b >> 7)) & 0xffffffff;
    }
    return 'art_${a.toRadixString(16)}_${b.toRadixString(16)}_${url.length}';
  }

  Future<Picture?> _load(String url) async {
    File? file;
    Uint8List? bytes;
    try {
      file = File('${(await getTemporaryDirectory()).path}/${fileName(url)}');
      if (await file.exists() &&
          DateTime.now().difference(await file.lastModified()).inDays < 7) {
        bytes = await file.readAsBytes();
      }
    } catch (_) {}
    if (bytes == null) {
      bytes = await api.picture(url);
      if (bytes != null) {
        try { await file?.writeAsBytes(bytes, flush: true); } catch (_) {}
      }
    }
    final pic = bytes == null ? null : await _read(bytes, file);
    if (pic == null) {
      _failed[url] = DateTime.now();
      try { await file?.delete(); } catch (_) {}
      return null;
    }
    if (_ready.length > 250) _ready.remove(_ready.keys.first);
    return _ready[url] = pic;
  }

  static Future<Picture?> _read(Uint8List bytes, File? file) async {
    final head = String.fromCharCodes(bytes.take(600)).toLowerCase();
    if (head.contains('<svg') || (head.trimLeft().startsWith('<?xml') && !head.contains('<html'))) {
      return Picture(bytes, true, file);
    }
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final info = await ui.ImageDescriptor.encoded(buffer);
      final w = info.width;
      final codec = await info.instantiateCodec(targetWidth: 40, targetHeight: 40);
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData();
      image.dispose();
      codec.dispose();
      info.dispose();
      if (data == null) return Picture(bytes, false, file);
      final a = analysePixels(data);
      return Picture(bytes, false, file,
          plate: a.plate, tint: a.tint, padded: a.padded, small: w < 128, width: w.toDouble());
    } catch (_) {
      return null;                              // not a picture Android can show
    }
  }
}

/// A picture once it's there, [fallback] until then or when it can't be shown.
class ArtBox extends StatefulWidget {
  final Pictures pictures;
  final String url;
  final Widget fallback;
  final Widget Function(Picture p)? builder;
  final BoxFit fit;
  const ArtBox(this.pictures, this.url, {super.key, required this.fallback, this.builder, this.fit = BoxFit.contain});
  @override
  State<ArtBox> createState() => _ArtBoxState();
}

class _ArtBoxState extends State<ArtBox> {
  Picture? _pic;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void didUpdateWidget(ArtBox old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _load();
  }

  void _load() {
    final url = widget.url;
    _pic = widget.pictures.cached(url);
    if (_pic != null || url.isEmpty) return;
    widget.pictures.load(url).then((p) {
      if (mounted && widget.url == url && p != null) setState(() => _pic = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _pic;
    if (p == null) return widget.fallback;
    return widget.builder?.call(p) ?? ColoredBox(color: const Color(0xFFECECEF), child: p.widget(fit: widget.fit));
  }
}

/// A station's logo in a small rounded square.
class Logo extends StatelessWidget {
  final Pictures pictures;
  final String url;
  final double size, radius;
  final Color? background;
  const Logo(this.pictures, this.url, {super.key, this.size = 46, this.radius = 10, this.background});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size, height: size, color: background ?? context.c.surface2,
          child: ArtBox(pictures, url,
              fallback: Center(child: TsIcon('radio', size: size * .48, color: context.c.faint))),
        ),
      );
}
