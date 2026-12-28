import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'art.dart';
import 'native.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// The feeds give 400-600 pixels; the same servers have 1000.
String bigCover(String u) => u
    .replaceFirst('/400x400/', '/1000x1000/')
    .replaceFirstMapped(RegExp(r'/500x500-(\w+-\d+-\d+-\d+)\.jpg'), (m) => '/1000x1000-${m[1]}.jpg')
    .replaceFirst('/600x600bb.', '/1000x1000bb.');

List<(String, String)> findLinks(Song v) {
  final q = Uri.encodeComponent([v.artist, v.title].where((x) => x.isNotEmpty).join(' '));
  return [
    ('Spotify', 'https://open.spotify.com/search/$q'),
    ('YouTube', 'https://www.youtube.com/results?search_query=$q'),
    ('Apple Music', 'https://music.apple.com/search?term=$q'),
  ];
}
String shareText(Song v) =>
    '🎵 ${v.text}${v.station.isNotEmpty ? '\n📻 on ${v.station}' : ''}\n▶ ${findLinks(v)[1].$2}';
String coverName(Song v) {
  final n = v.text.replaceAll(RegExp(r'[^\p{L}\p{N} _-]+', unicode: true), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  return n.isEmpty ? 'cover' : n.length > 60 ? n.substring(0, 60) : n;
}

void openCover(BuildContext context, Store s) {
  final v = s.song;
  if (v == null) return;
  Navigator.of(context).push(PageRouteBuilder(
    opaque: true, pageBuilder: (_, _, _) => CoverView(store: s, song: v),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

/// The cover full screen. It keeps the song that was tapped, even if the radio moves on.
class CoverView extends StatefulWidget {
  final Store store;
  final Song song;
  const CoverView({super.key, required this.store, required this.song});
  @override
  State<CoverView> createState() => _CoverViewState();
}

class _CoverViewState extends State<CoverView> {
  Store get s => widget.store;
  Song get v => widget.song;
  Picture? pic;
  bool isCover = false;
  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final small = await s.pictures.load(v.cover);
    if (!mounted) return;
    if (small == null) {
      final logo = await s.pictures.load(v.stationArt);
      if (mounted) setState(() => pic = logo);
      return;
    }
    setState(() { pic = small; isCover = true; });
    final big = bigCover(v.cover);
    if (big == v.cover) return;
    final hi = await s.pictures.load(big);
    if (mounted && hi != null) setState(() => pic = hi);
  }

  bool get _png => pic != null && pic!.bytes.length > 4 && pic!.bytes[1] == 0x50 && pic!.bytes[2] == 0x4E;
  String get _file => '${coverName(v)}${_png ? '.png' : '.jpg'}';
  String get _mime => _png ? 'image/png' : 'image/jpeg';

  Future<void> _share() async {
    final files = <XFile>[];
    if (isCover && pic != null) {
      final dir = await Directory('${(await getTemporaryDirectory()).path}/share').create();
      final f = File('${dir.path}/$_file');
      await f.writeAsBytes(pic!.bytes);
      files.add(XFile(f.path, mimeType: _mime));
    }
    await SharePlus.instance.share(ShareParams(text: shareText(v), title: v.text, files: files.isEmpty ? null : files));
  }

  Future<void> _open(String url) async {
    var ok = false;
    try { ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication); } catch (_) {}
    if (!ok) s.toast("Couldn't open that", error: true);
  }

  Future<void> _save() async {
    if (!isCover || pic == null) return;
    var ok = false;
    try { ok = await Native.savePicture(pic!.bytes, _file, _mime); } catch (_) {}
    if (ok) { s.toast('Picture saved to your gallery'); } else { await _share(); }
  }

  @override
  Widget build(BuildContext context) {
    final p = pic, white = Colors.white;
    return Theme(data: buildTheme(Tc.night), child: Scaffold(
      backgroundColor: const Color(0xFF0D0E11),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: () => Navigator.pop(context),
        onVerticalDragEnd: (d) { if ((d.primaryVelocity ?? 0) > 500) Navigator.pop(context); },
        child: Stack(fit: StackFit.expand, children: [
          if (p != null && !p.svg) ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
              child: ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x99000000), BlendMode.darken), child: p.widget(fit: BoxFit.cover))),
          SafeArea(child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight && box.maxHeight < 700;
            final side = (wide ? box.maxHeight - 48 : box.maxWidth - 40).clamp(120.0, wide ? 560.0 : box.maxHeight * .58).toDouble();
            final art = GestureDetector(onTap: () {}, onLongPress: _save, child: Semantics(
              image: true, label: v.text, onLongPressHint: 'Save the picture',
              child: Container(width: side, height: side, clipBehavior: Clip.antiAlias, alignment: Alignment.center,
                  decoration: BoxDecoration(color: isCover ? const Color(0xFF2A2C33) : p?.plate ?? const Color(0xFF2A2C33), borderRadius: BorderRadius.circular(18)),
                  child: p == null ? TsIcon('note', size: 64, color: Colors.white38)
                      : isCover ? SizedBox.expand(child: p.widget(fit: BoxFit.cover)) : SizedBox(width: side * .7, height: side * .7, child: p.widget()))));
            final info = ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(v.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: white)),
              if (v.artist.isNotEmpty) Text(v.artist, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: Colors.white70)),
              if (v.station.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('on ${v.station}', style: const TextStyle(fontSize: 13.5, color: Colors.white60))),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: _btn('share', 'Share', const Color(0xFFED914C), const Color(0xFF0F0A07), _share)), const SizedBox(width: 10),
                Expanded(child: _btn('chat', 'WhatsApp', const Color(0xFF25D366), const Color(0xFF0B2E17),
                    () => _open('https://wa.me/?text=${Uri.encodeComponent(shareText(v))}'))),
              ]),
              const SizedBox(height: 18),
              const Text('FIND THIS SONG', style: TextStyle(fontSize: 12, letterSpacing: 1, color: Colors.white60)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                for (final (name, url) in findLinks(v)) Tap(onTap: () => _open(url), radius: 100, color: Colors.white10, border: Colors.white24,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text(name, style: TextStyle(fontWeight: FontWeight.w600, color: white))),
              ]),
              if (isCover) const Padding(padding: EdgeInsets.only(top: 14),
                  child: Text('Hold the picture to save it', style: TextStyle(fontSize: 12.5, color: Colors.white54))),
            ]));
            return Center(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), child: wide
                ? Row(mainAxisSize: MainAxisSize.min, children: [art, const SizedBox(width: 32), Flexible(child: info)])
                : Column(children: [art, const SizedBox(height: 20), info])));
          })),
          SafeArea(child: Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.all(12),
              child: RoundBtn('close', label: 'Close', size: 46, color: Colors.white24, border: Colors.transparent, iconColor: white, onTap: () => Navigator.pop(context))))),
        ]),
      ),
    ));
  }

  Widget _btn(String icon, String text, Color bg, Color fg, VoidCallback onTap) => Tap(
        onTap: onTap, radius: 14, color: bg, height: 52,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TsIcon(icon, size: 19, color: fg), const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg)),
        ]));
}
