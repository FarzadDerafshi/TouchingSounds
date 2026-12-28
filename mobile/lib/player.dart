import 'package:flutter/material.dart';

import 'api.dart';
import 'art.dart';
import 'cover.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// The song's cover, or the station's logo on its plate.
class NowArt extends StatelessWidget {
  final double size, radius;
  final bool badge;
  const NowArt({super.key, required this.size, required this.radius, this.badge = false});

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, v = s.view;
    Widget none() => Container(color: c.surface2, alignment: Alignment.center,
        child: TsIcon('note', size: size * .28, color: c.faint));
    Widget logo() => v.art.isEmpty ? none() : ArtBox(s.pictures, v.art, key: ValueKey('l${v.art}'), fallback: none(),
        builder: (p) {
          final w = p.svg || p.padded ? size * .82 : p.small ? (p.width * 1.5).clamp(64.0, size * .66).toDouble() : size;
          return AnimatedContainer(duration: const Duration(milliseconds: 500), color: p.plate, alignment: Alignment.center,
              child: SizedBox(width: w.clamp(0, size).toDouble(), height: w.clamp(0, size).toDouble(), child: p.widget()));
        });
    final cover = v.cover;
    final box = Container(
      width: size, height: size, clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), color: c.surface2,
          boxShadow: badge ? [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 12), spreadRadius: -8)] : null),
      child: cover.isEmpty ? logo() : ArtBox(s.pictures, cover, key: ValueKey(cover), fallback: logo(),
          builder: (p) => SizedBox.expand(child: p.widget(fit: BoxFit.cover))),
    );
    if (!badge) return box;
    return SizedBox(width: size, height: size, child: Stack(clipBehavior: Clip.none, children: [
      Opacity(opacity: s.offline ? .4 : 1, child: box),
      if (cover.isNotEmpty && v.art.isNotEmpty) Positioned(left: -6, top: -6, child: ArtBox(s.pictures, v.art,
          key: ValueKey('b${v.art}'), fallback: const SizedBox(),
          builder: (p) => Container(width: 42, height: 42, clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: p.plate, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.surface, width: 3)),
              child: p.widget()))),
      if (s.sounding && !s.offline) const Positioned(right: -6, bottom: -6, child: _Bars()),
    ]));
  }
}

class _Bars extends StatefulWidget {
  const _Bars();
  @override
  State<_Bars> createState() => _BarsState();
}
class _BarsState extends State<_Bars> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1050));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _a.stop() : _a.repeat();
  }
  @override
  void dispose() { _a.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ExcludeSemantics(child: Container(
      width: 40, height: 40,
      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle, border: Border.all(color: c.surface, width: 3)),
      child: RepaintBoundary(child: AnimatedBuilder(animation: _a, builder: (_, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final d in [.0, .3, .6]) Container(
          width: 3, margin: const EdgeInsets.symmetric(horizontal: 1.5),
          height: 5 + 9 * (1 - (2 * ((_a.value + d) % 1) - 1).abs()),
          decoration: BoxDecoration(color: c.onAccent, borderRadius: BorderRadius.circular(2)),
        ),
      ]))),
    ));
  }
}

class PlayerView extends StatelessWidget {
  final void Function(int slot) onAssign;
  const PlayerView({super.key, required this.onAssign});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Column(children: [
      const HeroCard(),
      const SizedBox(height: 12),
      _Dim(off: s.offline, child: PresetsCard(onAssign: onAssign)),
      if (s.sources.isNotEmpty && !s.phoneMode) ...[
        const SizedBox(height: 12),
        _Dim(off: s.offline, child: const SourceCard()),
      ],
    ]);
  }
}

class _Dim extends StatelessWidget {
  final bool off;
  final Widget child;
  const _Dim({required this.off, required this.child});
  @override
  Widget build(BuildContext context) =>
      IgnorePointer(ignoring: off, child: Opacity(opacity: off ? .4 : 1, child: child));
}

class HeroCard extends StatelessWidget {
  const HeroCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, v = s.view;
    final shown = v.cover.isNotEmpty && s.pictures.cached(v.cover) != null ? v.cover : v.art;
    return ArtBox(s.pictures, shown, fallback: _card(context, s, c, null), builder: (p) => _card(context, s, c, p.tint));
  }

  Widget _card(BuildContext context, Store s, Tc c, Color? tint) {
    final v = s.view, song = s.song;
    final art = NowArt(size: 184, radius: 22, badge: true);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 900), width: double.infinity,
      decoration: BoxDecoration(
        color: c.surface, borderRadius: BorderRadius.circular(26), border: Border.all(color: c.border),
        gradient: RadialGradient(center: Alignment.topCenter, radius: 1.15, colors: [
          Color.alphaBlend((tint ?? c.accent).withValues(alpha: (tint == null ? .5 : 1) * (c.dark ? .28 : .15)), c.surface2),
          c.surface,
        ]),
      ),
      child: Stack(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 20),
          child: Column(children: [
            song != null && !s.tuning && !s.offline
                ? Semantics(button: true, label: 'Show the cover large, and share this song',
                    child: GestureDetector(onTap: () => openCover(context, s), child: art))
                : AnimatedOpacity(opacity: s.tuning ? .7 : 1, duration: const Duration(milliseconds: 300), child: art),
            const SizedBox(height: 18),
            if (s.offline) _offline(s, c) else _info(context, s, c, v),
            const SizedBox(height: 16),
            _Dim(off: s.offline, child: Column(children: [_transport(context, s, c), const SizedBox(height: 18), const VolumeRow()])),
          ]),
        ),
        if (!s.phoneMode && !s.offline) Positioned(top: 12, right: 12, child: Opacity(
          opacity: s.powerBusy ? .5 : 1,
          child: RoundBtn('power', size: 44, iconSize: 18,
              label: s.standby ? 'Turn the speaker on' : 'Switch the speaker to standby',
              color: s.standby ? c.accentSoft : c.surface2, iconColor: s.standby ? c.accentHi : c.dim,
              border: s.standby ? c.accent : c.border, onTap: s.powerBusy ? null : s.togglePower),
        )),
      ]),
    );
  }

  Widget _offline(Store s, Tc c) => Column(children: [
        Semantics(liveRegion: true, child: Text(s.offTitle, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.red))),
        const SizedBox(height: 6),
        Text(s.offText, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.5, color: c.dim)),
        const SizedBox(height: 12),
        SheetBtn(s.retrying ? 'Trying…' : 'Try again', onTap: s.retrying ? null : s.retryNow),
      ]);

  Widget _info(BuildContext context, Store s, Tc c, NowView v) {
    final st = s.current;
    Widget chip(String icon, String text, VoidCallback onTap, {bool on = false}) => Tap(
          onTap: onTap, radius: 100, color: c.surface2, border: c.border,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            TsIcon(icon, size: 16, color: on ? c.heart : c.dim, filled: on), const SizedBox(width: 7),
            Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? c.heart : c.dim)),
          ]));
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(100)),
        child: Text(v.badge.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .6, color: c.accentHi)),
      ),
      const SizedBox(height: 10),
      AnimatedSwitcher(duration: const Duration(milliseconds: 350), child: Column(key: ValueKey('${v.title}\n${v.sub}'), children: [
        Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25)),
        const SizedBox(height: 4),
        Text(v.sub.isEmpty ? ' ' : v.sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: c.dim)),
      ])),
      if (st != null) Padding(padding: const EdgeInsets.only(top: 12), child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        chip('heart', s.isFavorite(st) ? 'Favorited' : 'Favorite', () => s.toggleFavorite(st), on: s.isFavorite(st)),
        if (!s.phoneMode) chip('pin', 'Save to preset', () => showPresetSheet(context, s, st)),
      ])),
    ]);
  }

  Widget _transport(BuildContext context, Store s, Tc c) {
    final next = s.alarmSummary?['next'] as Map?, bad = s.alarmSummary?['problem'] as Map?;
    return Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (s.hasTracks) RoundBtn('prev', label: 'Previous track', onTap: () => s.key('PREV_TRACK')),
      Semantics(button: true, label: s.showPause ? 'Pause' : 'Play', excludeSemantics: true, onTap: s.togglePlay,
        child: Container(
          width: 68, height: 68,
          decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.accentHi, c.accentLo]),
              boxShadow: [BoxShadow(color: c.accent.withValues(alpha: .4), blurRadius: 20, offset: const Offset(0, 8), spreadRadius: -6)]),
          child: Material(color: Colors.transparent, shape: const CircleBorder(), clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: s.togglePlay, child: Center(child: TsIcon(s.showPause ? 'pause' : 'play', size: 28, color: c.onAccent)))),
        )),
      if (s.hasTracks) RoundBtn('next', label: 'Next track', onTap: () => s.key('NEXT_TRACK')),
      if (!s.standby) RoundBtn('stop', label: 'Stop', iconSize: 22, onTap: () => s.key('STOP')),
      if (!s.phoneMode) Ticking(every: const Duration(seconds: 10), builder: (context) {
        final left = s.sleepLeft, on = left > 0;
        return RoundBtn('sleep', label: on ? 'Sleep timer: standby in ${sleepWords(left)}' : 'Sleep timer',
            color: on ? c.accentSoft : null, border: on ? c.accent : null, onTap: () => showSleepSheet(context, s),
            child: on ? Text(fmtSleep(left), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.accentHi)) : null);
      }),
      if (!s.phoneMode) Stack(clipBehavior: Clip.none, children: [
        RoundBtn('alarm',
            label: (next != null ? 'Next alarm: ${whenText(next['at'])}' : 'Alarms') + (bad != null ? ". Last alarm didn't play: ${bad['msg']}" : ''),
            color: next != null ? c.accentSoft : null, border: next != null ? c.accent : null, onTap: () => showAlarmSheet(context, s),
            child: next != null ? Text('${next['time']}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.accentHi)) : null),
        if (bad != null) Positioned(top: 1, right: 1, child: Container(width: 12, height: 12,
            decoration: BoxDecoration(color: c.red, shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)))),
      ]),
    ]);
  }
}

class VolumeRow extends StatelessWidget {
  const VolumeRow({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Row(children: [
      RoundBtn(s.muted ? 'muted' : 'volume', label: s.muted ? 'Turn the sound on' : 'Mute', size: 44, radius: 12, iconSize: 18,
          iconColor: s.muted ? c.red : c.dim, onTap: () => s.key('MUTE')),
      Expanded(child: Slider(value: s.volume.clamp(0, 100).toDouble(), max: 100, label: '${s.volume}',
          semanticFormatterCallback: (v) => 'Volume ${v.round()}', onChanged: (v) => s.setVolume(v.round()))),
      SizedBox(width: 30, child: Text('${s.volume}', textAlign: TextAlign.right,
          style: TextStyle(fontSize: 13, color: c.faint, fontFeatures: const [FontFeature.tabularFigures()]))),
    ]);
  }
}

/// One of the six preset buttons.
class PresetTile extends StatelessWidget {
  final int slot;
  final Preset? preset;
  final VoidCallback? onTap;
  final bool playing, picking, edit, armed;
  const PresetTile(this.slot, this.preset, {super.key, required this.onTap, this.playing = false, this.picking = false, this.edit = false, this.armed = false});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, p = preset;
    final name = p == null ? 'Empty' : p.name;
    return Opacity(opacity: onTap == null ? .45 : 1, child: Tap(
      onTap: onTap, height: 84,
      label: armed ? 'Tap again to clear preset $slot: $name' : edit && p != null ? 'Clear preset $slot: $name'
          : 'Preset $slot: ${p == null ? 'empty' : name}${playing ? ', playing' : ''}',
      color: picking ? c.accentSoft : c.surface2,
      border: armed ? c.red : playing || picking ? c.accent : c.border, borderWidth: armed || playing ? 2 : 1,
      child: Stack(children: [
        Positioned(top: 6, left: 8, child: Text('$slot', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.accent))),
        if (edit && p != null) Positioned(top: 6, right: 7, child: TsIcon('close', size: 16, color: armed ? c.red : c.dim)),
        Positioned.fill(left: 8, right: 8, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          p == null ? SizedBox(width: 34, height: 34, child: Center(child: TsIcon('plus', size: 20, color: picking ? c.accentHi : c.faint)))
              : Logo(s.pictures, p.favicon, size: 34, radius: 8, background: c.surface),
          const SizedBox(height: 6),
          Text(armed ? 'Clear?' : name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: armed ? FontWeight.w700 : FontWeight.w500,
                  color: armed ? c.red : p == null ? c.faint : c.text)),
        ])),
      ]),
    ));
  }
}

class PresetGrid extends StatelessWidget {
  final Widget Function(int slot) tile;
  const PresetGrid({super.key, required this.tile});
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final row in [[1, 2, 3], [4, 5, 6]]) Padding(
          padding: EdgeInsets.only(top: row.first == 4 ? 9 : 0),
          child: Row(children: [
            for (final i in row) ...[if (i != row.first) const SizedBox(width: 9), Expanded(child: tile(i))],
          ]),
        ),
      ]);
}

class PresetsCard extends StatelessWidget {
  final void Function(int slot) onAssign;
  const PresetsCard({super.key, required this.onAssign});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, edit = s.presetEdit && !s.phoneMode;
    final any = s.presets.any((p) => p.source.isNotEmpty);
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 34, child: Row(children: [
        const Expanded(child: CardTitle('Presets')),
        if (any && !s.phoneMode) TextButton(onPressed: () => s.editPresets(!edit),
            child: Text(edit ? 'Done' : 'Edit', style: TextStyle(color: c.accentHi, fontWeight: FontWeight.w600))),
      ])),
      const SizedBox(height: 6),
      PresetGrid(tile: (i) {
        final p = s.preset(i), armed = s.armedSlot == i;
        return PresetTile(i, p, playing: p != null && s.presetPlays(p), picking: s.assignSlot == i, edit: edit, armed: armed,
            onTap: edit ? (p == null ? null : () => armed ? s.clearPreset(p) : s.armPreset(i))
                : p != null ? () => s.playPreset(p) : s.phoneMode ? null : () => onAssign(i));
      }),
      const SizedBox(height: 10),
      Text(
        edit ? 'Tap a preset, then tap it again to clear that button on the speaker.'
            : s.phoneMode ? "These are the main speaker's presets. Tap one to play it here."
            : 'Tap to play, or tap an empty button to pick a station for it. To change a button, use Save to preset on any station.',
        style: TextStyle(fontSize: 12.5, height: 1.5, color: c.faint)),
    ]));
  }
}

class SourceCard extends StatelessWidget {
  const SourceCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CardTitle('Source'),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final x in s.sources) Expanded(child: Tap(
            onTap: () => s.selectSource(x.source, x.account), radius: 9, height: 46, selected: s.source == x.source,
            color: s.source == x.source ? c.surface : null, border: s.source == x.source ? c.border : null,
            child: Center(child: Text(x.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                color: s.source == x.source ? c.accentHi : c.dim))),
          )),
        ]),
      ),
    ]));
  }
}

/// Shown over the library on a phone.
class MiniPlayer extends StatelessWidget {
  final VoidCallback onOpen;
  const MiniPlayer({super.key, required this.onOpen});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 8), child: Tap(
      onTap: onOpen, radius: 16, color: c.surface, border: c.border, padding: const EdgeInsets.all(8),
      child: Row(children: [
        const NowArt(size: 46, radius: 10), const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.view.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          Text(s.view.mini, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.faint)),
        ])),
        RoundBtn(s.showPause ? 'pause' : 'play', label: s.showPause ? 'Pause' : 'Play', size: 46, iconSize: 20,
            color: c.accent, border: c.accent, iconColor: c.onAccent, onTap: s.togglePlay),
      ]),
    ));
  }
}

