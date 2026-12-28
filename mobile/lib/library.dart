import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'art.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

class StationRow extends StatelessWidget {
  final Station st;
  final VoidCallback? onAssigned;
  const StationRow(this.st, {super.key, this.onAssigned});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, fav = s.isFavorite(st), assigning = s.assignSlot > 0;
    void pick() {
      FocusManager.instance.primaryFocus?.unfocus();
      if (assigning) { s.assign(st); onAssigned?.call(); } else { s.playStation(st); }
    }
    Widget act(String icon, String label, VoidCallback onTap, {bool filled = false, bool play = false}) => RoundBtn(icon,
        label: label, onTap: onTap, size: 44, iconSize: 20, border: Colors.transparent, color: play ? c.accent : Colors.transparent,
        child: TsIcon(icon, size: 20, filled: filled, color: play ? c.onAccent : filled ? c.heart : c.faint));
    return Tap(
      onTap: pick, color: c.surface, border: s.isCurrent(st) ? c.accent : c.border, padding: const EdgeInsets.all(10),
      child: Row(children: [
        Logo(s.pictures, st.favicon), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(st.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(st.meta.isEmpty ? st.url : st.meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.faint)),
        ])),
        act('heart', fav ? 'Remove from favorites' : 'Add to favorites', () => s.toggleFavorite(st), filled: fav),
        if (!assigning && !s.phoneMode) act('pin', 'Save to preset', () => showPresetSheet(context, s, st)),
        if (!assigning) act('play', 'Play ${st.name}', pick, play: true),
      ]),
    );
  }
}

class StationList extends StatelessWidget {
  final List<Station> list;
  final String emptyIcon, emptyText;
  final Widget? foot;
  final VoidCallback? onAssigned;
  final double bottom;
  const StationList(this.list, {super.key, required this.emptyIcon, required this.emptyText, this.foot, this.onAssigned, this.bottom = 16});
  @override
  Widget build(BuildContext context) {
    if (list.isEmpty) return EmptyNote(emptyIcon, emptyText);
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 760 ? 2 : 1, rows = (list.length / cols).ceil();
      return ListView.separated(
        padding: EdgeInsets.only(bottom: bottom), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows + (foot != null ? 1 : 0), separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) => i == rows ? foot! : Row(children: [
          for (var k = 0; k < cols; k++) ...[
            if (k > 0) const SizedBox(width: 8),
            Expanded(child: i * cols + k < list.length ? StationRow(list[i * cols + k], onAssigned: onAssigned) : const SizedBox()),
          ],
        ]),
      );
    });
  }
}

class EmptyNote extends StatelessWidget {
  final String icon, text;
  const EmptyNote(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.topCenter, child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 34, 20, 20),
      child: Column(children: [
        TsIcon(icon, size: 36, color: context.c.faint), const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, height: 1.6, color: context.c.dim)),
      ])));
}

class SearchView extends StatefulWidget {
  final VoidCallback? onAssigned;
  final double bottom;
  const SearchView({super.key, this.onAssigned, this.bottom = 16});
  @override
  State<SearchView> createState() => _SearchViewState();
}
class _SearchViewState extends State<SearchView> {
  final _text = TextEditingController();
  Timer? _wait;
  bool _filled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_filled) { _filled = true; _text.text = context.store.query; }
  }
  @override
  void dispose() { _wait?.cancel(); _text.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Column(children: [
      TextField(
        controller: _text, textInputAction: TextInputAction.search, autocorrect: false,
        style: const TextStyle(fontSize: 16),
        decoration: InputDecoration(
          hintText: 'Search stations, or paste a stream URL',
          prefixIcon: Padding(padding: const EdgeInsets.all(14), child: TsIcon('search', size: 18, color: c.faint)),
          suffixIcon: _text.text.isEmpty ? null : IconButton(tooltip: 'Clear', icon: TsIcon('close', size: 16, color: c.faint),
              onPressed: () { setState(_text.clear); s.search(''); }),
        ),
        onChanged: (v) {
          setState(() {});
          _wait?.cancel();
          _wait = Timer(const Duration(milliseconds: 450), () => s.search(v));
        },
        onSubmitted: (v) { _wait?.cancel(); s.search(v); },
      ),
      const SizedBox(height: 12),
      Expanded(child: s.searching ? const Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.all(30), child: Spinner(size: 28)))
          : StationList(s.results, onAssigned: widget.onAssigned, bottom: widget.bottom, emptyIcon: 'radio',
              emptyText: s.query.length < 2
                  ? 'Search over 50,000 stations from radio-browser.info by name, e.g. Europa Plus or BBC.\nYou can also paste a stream URL to play it.'
                  : "No stations found for “${s.query}”.\nTry a shorter name, or paste the station's stream URL.")),
    ]);
  }
}

class FavoritesView extends StatelessWidget {
  final VoidCallback? onAssigned;
  final double bottom;
  const FavoritesView({super.key, this.onAssigned, this.bottom = 16});
  @override
  Widget build(BuildContext context) => StationList(context.store.favorites.reversed.toList(), onAssigned: onAssigned, bottom: bottom,
      emptyIcon: 'heart', emptyText: 'No favorites yet.\nTap the heart on any station to keep it here.');
}

class RecentView extends StatelessWidget {
  final VoidCallback? onAssigned;
  final double bottom;
  const RecentView({super.key, this.onAssigned, this.bottom = 16});
  @override
  Widget build(BuildContext context) => StationList(context.store.recent, onAssigned: onAssigned, bottom: bottom,
      emptyIcon: 'clock', emptyText: 'Stations you play from this app show up here.',
      foot: Align(alignment: Alignment.centerRight, child: TextButton(onPressed: context.store.clearRecent,
          child: Text('Clear history', style: TextStyle(color: context.c.accentHi)))));
}

class AssignBanner extends StatelessWidget {
  const AssignBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    if (s.assignSlot == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.accent)),
      child: Row(children: [
        Expanded(child: Text('Choose a station for preset ${s.assignSlot}', style: TextStyle(fontWeight: FontWeight.w600, color: c.accentHi))),
        TextButton(onPressed: s.cancelAssign, child: Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, color: c.accentHi))),
      ]),
    );
  }
}
