import 'package:flutter/material.dart';

import 'api.dart';
import 'player.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> showPresetSheet(BuildContext context, Store s, Station st) => showSheet(context, (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SheetHead('Save to a preset button', st.name),
        PresetGrid(tile: (i) => PresetTile(i, ctx.store.preset(i), onTap: () { Navigator.pop(ctx); s.savePreset(i, st); })),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerRight, child: SheetBtn('Cancel', onTap: () => Navigator.pop(ctx))),
      ]));

Future<void> showSleepSheet(BuildContext context, Store s) => showSheet(context, (ctx) {
      final c = ctx.c, left = s.sleepLeft, on = left > 0;
      Widget opt(int m) => Expanded(child: Tap(
            onTap: () { Navigator.pop(ctx); s.setSleep(m); }, color: c.surface2, height: 66,
            border: on && s.sleepMinutes == m ? c.accent : c.border,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(m < 60 ? '$m' : m == 90 ? '1.5' : '${m ~/ 60}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(m < 60 ? 'min' : m == 60 ? 'hour' : 'hours', style: TextStyle(fontSize: 12, color: c.dim)),
            ])));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SheetHead('Sleep timer', on ? 'Standby in ${sleepWords(left)}. Pick a new time, or turn it off.'
            : 'The speaker fades out over the last minute, then switches to standby.'),
        Row(children: [opt(15), const SizedBox(width: 9), opt(30), const SizedBox(width: 9), opt(45)]),
        const SizedBox(height: 9),
        Row(children: [opt(60), const SizedBox(width: 9), opt(90), const SizedBox(width: 9), opt(120)]),
        const SizedBox(height: 16),
        Row(children: [
          if (on) SheetBtn('Turn off', danger: true, onTap: () { Navigator.pop(ctx); s.setSleep(0); }),
          const Spacer(),
          SheetBtn('Cancel', onTap: () => Navigator.pop(ctx)),
        ]),
      ]);
    });

Future<void> showAlarmSheet(BuildContext context, Store s) async {
  final r = await s.api.get('/api/alarms');
  if (r is! List || !context.mounted) return;
  await showSheet(context, (_) => AlarmSheet(store: s, alarms: r.cast<Map>()));
  s.refresh();
}

Future<String?> pickTime(BuildContext context, String now) async {
  final p = now.split(':');
  final t = await showTimePicker(context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p.first) ?? 7, minute: int.tryParse(p.last) ?? 0),
      builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!));
  return t == null ? null : '${two(t.hour)}:${two(t.minute)}';
}

/// The stations to wake up to, by group; each address once.
List<({String group, Station st})> alarmStations(Store s, Station? chosen) {
  final seen = <String>{};
  return [
    for (final (group, list) in [
      ('This alarm', [?chosen]),
      ('Presets', ([...s.presets]..sort((a, b) => a.id - b.id)).map((p) => p.station)),
      ('Favorites', s.favorites.reversed), ('Recent', s.recent),
    ])
      for (final st in list) if (st.url.isNotEmpty && seen.add(st.url)) (group: group, st: st),
  ];
}

class AlarmSheet extends StatefulWidget {
  final Store store;
  final List<Map> alarms;
  const AlarmSheet({super.key, required this.store, required this.alarms});
  @override
  State<AlarmSheet> createState() => _AlarmSheetState();
}

class _AlarmSheetState extends State<AlarmSheet> {
  late List<Map> alarms = widget.alarms;
  Store get s => widget.store;
  bool form = false, busy = false;
  Map? editing;
  String time = '07:00';
  Set<int> days = {};
  double volume = 25;
  List<({String group, Station st})> stations = [];
  String url = '';

  void edit(Map? a) {
    final st = a == null ? null : Station.from(a['station'] as Map);
    final list = alarmStations(s, st);
    if (list.isEmpty) return s.toast('Play a station or save a preset first, then set an alarm for it', error: true);
    final want = st?.url ?? s.current?.url ?? '';
    setState(() {
      form = true; editing = a; stations = list;
      time = a == null ? '07:00' : '${a['time']}';
      days = a == null ? {0, 1, 2, 3, 4} : {...(a['days'] as List).cast<int>()};
      url = list.any((x) => x.st.url == want) ? want : list.first.st.url;
      volume = a == null ? (s.volume == 0 ? 25 : s.volume).clamp(15, 40).toDouble() : (a['volume'] as num).toDouble();
    });
  }

  List<int> get sorted => days.toList()..sort();

  Future<void> save({bool ringNow = false}) async {
    setState(() => busy = true);
    final body = {'time': time, 'days': sorted, 'station': stations.firstWhere((x) => x.st.url == url).st.brief,
        'volume': volume.round(), 'tz': s.tz, 'enabled': true};
    final r = editing == null ? await s.api.post('/api/alarms', body) : await s.api.put('/api/alarms/${editing!['id']}', body);
    if (!mounted) return;
    setState(() => busy = false);
    if (r is! Map) return;
    editing = r;
    final all = await s.api.get('/api/alarms', quiet: true);
    if (!mounted) return;
    if (all is List) alarms = all.cast<Map>();
    if (ringNow) {
      if (await s.api.post('/api/alarms/${r['id']}/test') == null || !mounted) return;
      Navigator.pop(context);
      s.toast('Ringing now: it gets louder over a minute and a half');
    } else {
      setState(() => form = false);
      s.toast(r['next'] != null ? 'Alarm ${whenText(r['next'])}' : 'Alarm saved');
    }
    s.refresh();
  }

  Future<void> remove() async {
    if (await s.api.delete('/api/alarms/${editing!['id']}') == null || !mounted) return;
    setState(() { alarms = alarms.where((a) => a['id'] != editing!['id']).toList(); editing = null; form = false; });
    s.toast('Alarm deleted');
    s.refresh();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !form,
        onPopInvokedWithResult: (did, _) { if (!did) setState(() => form = false); },
        child: form ? _form(context) : _list(context));

  Widget _list(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SheetHead('Alarms', alarms.isNotEmpty ? 'On ${s.deviceName}. Tap an alarm to change it.'
            : 'Wake up to a station on ${s.deviceName}, even with this device locked or the app closed.'),
        if (alarms.isEmpty) Padding(padding: const EdgeInsets.all(18),
            child: Text('No alarms yet.', textAlign: TextAlign.center, style: TextStyle(color: context.c.faint))),
        for (final a in alarms) Padding(padding: const EdgeInsets.only(bottom: 8), child: _row(context, a)),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          SheetBtn('New alarm', main: true, onTap: () => edit(null)), const SizedBox(width: 8),
          SheetBtn('Close', onTap: () => Navigator.pop(context)),
        ]),
      ]);

  Widget _row(BuildContext context, Map a) {
    final c = context.c, on = a['enabled'] == true, last = a['last'] as Map?, ringing = a['ringing'] == true;
    final when = on && a['next'] != null ? ' · ${whenText(a['next'])}' : on ? '' : ' · off';
    return Tap(
      onTap: () => edit(a), color: c.surface2, border: c.border, padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(children: [
        Opacity(opacity: on ? 1 : .5, child: Text('${a['time']}', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(daysText((a['days'] as List).cast<int>()) + when, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          Text('${a['station']['name']} · volume ${a['volume']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.dim)),
          if (ringing) Text('Ringing now', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.accentHi))
          else if (last != null) Text('${whenText(last['at'])}: ${last['msg']}', style: TextStyle(fontSize: 12.5, color: last['ok'] == true ? c.faint : c.red)),
        ])),
        Semantics(label: 'Alarm ${a['time']}', child: Switch(value: on, onChanged: (v) async {
          setState(() => a['enabled'] = v);
          final r = await s.api.put('/api/alarms/${a['id']}', {'enabled': v});
          if (!mounted) return;
          setState(() { if (r is Map) { a.addAll(r); } else { a['enabled'] = !v; } });
          if (r is Map && v && r['next'] != null) s.toast('Alarm ${whenText(r['next'])}');
          s.refresh();
        })),
      ]),
    );
  }

  Widget _form(BuildContext context) {
    final c = context.c;
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 7),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.dim)));
    Widget hint(String t) => Padding(padding: const EdgeInsets.only(top: 6),
        child: Text(t, style: TextStyle(fontSize: 12.5, height: 1.4, color: c.faint)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(editing == null ? 'New alarm' : 'Change alarm', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Tap(label: 'Time $time', color: c.surface2, border: c.border, padding: const EdgeInsets.all(10),
          onTap: () async { final t = await pickTime(context, time); if (t != null && mounted) setState(() => time = t); },
          child: Text(time, textAlign: TextAlign.center, style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800))),
      label('Repeat'),
      Row(children: [
        for (var d = 0; d < 7; d++) ...[
          if (d > 0) const SizedBox(width: 6),
          Expanded(child: Tap(label: kDays[d], selected: days.contains(d), height: 44, radius: 10,
              color: days.contains(d) ? c.accentSoft : c.surface2, border: days.contains(d) ? c.accent : c.border,
              onTap: () => setState(() { if (!days.remove(d)) days.add(d); }),
              child: Center(child: Text(kDays[d].substring(0, 2), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                  color: days.contains(d) ? c.accentHi : c.dim))))),
        ],
      ]),
      hint(days.isEmpty ? 'No days picked: rings once, then switches itself off.' : '${daysText(sorted)}.'),
      label('Station'),
      StationPick(stations: stations, url: url, onPick: (u) => setState(() => url = u)),
      label('Wake-up volume  ${volume.round()}'),
      Slider(value: volume.clamp(5, 70), min: 5, max: 70, semanticFormatterCallback: (v) => 'Volume ${v.round()}',
          onChanged: (v) => setState(() => volume = v)),
      hint("Starts quietly and rises to this over a minute and a half. If the station won't play, a preset plays instead."),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
        if (editing != null) SheetBtn('Delete', danger: true, onTap: busy ? null : remove),
        SheetBtn('Try it', onTap: busy ? null : () => save(ringNow: true)),
        SheetBtn('Cancel', onTap: () => setState(() => form = false)),
        SheetBtn('Save', main: true, onTap: busy ? null : save),
      ]),
    ]);
  }
}

class StationPick extends StatelessWidget {
  final List<({String group, Station st})> stations;
  final String url;
  final void Function(String url) onPick;
  const StationPick({super.key, required this.stations, required this.url, required this.onPick});
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        initialValue: url, isExpanded: true, dropdownColor: context.c.surface2, menuMaxHeight: 420,
        decoration: InputDecoration(fillColor: context.c.surface2),
        selectedItemBuilder: (_) => [for (final x in stations) Text(x.st.name, maxLines: 1, overflow: TextOverflow.ellipsis)],
        items: [for (final x in stations) DropdownMenuItem(value: x.st.url, child: Row(children: [
          Expanded(child: Text(x.st.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8), Text(x.group, style: TextStyle(fontSize: 12, color: context.c.faint)),
        ]))],
        onChanged: (v) { if (v != null) onPick(v); },
      );
}
