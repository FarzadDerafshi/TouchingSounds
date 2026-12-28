part of 'wizard.dart';

// ── Your speakers ──
class _Speakers extends StatefulWidget {
  final _Wizard w;
  const _Speakers(this.w, {super.key});
  @override
  State<_Speakers> createState() => _SpeakersState();
}
class _SpeakersState extends State<_Speakers> {
  @override
  void initState() { super.initState(); widget.w.s.loadDevices().then((_) { if (mounted) setState(() {}); }); }
  @override
  Widget build(BuildContext context) => _Col([
        const _H('Your speakers'),
        _Rows([
          for (final d in widget.w.s.devices) _Row(d.name, lead: const _Ico('speaker'), trail: const _Pill('Settings'),
              sub: '${d.type.isEmpty ? d.id : d.type}${d.online ? '' : ' · offline'}', onTap: () => widget.w.go('speaker', d.id)),
        ]),
        _Btn('Add a speaker', onTap: () => widget.w.go('find')),
      ]);
}

// ── One speaker: restart, arriving and leaving, Wi-Fi, remove ──
class _Speaker extends StatefulWidget {
  final _Wizard w;
  final String host;
  const _Speaker(this.w, this.host, {super.key});
  @override
  State<_Speaker> createState() => _SpeakerState();
}

class _SpeakerState extends _Polling<_Speaker> {
  Store get s => widget.w.s;
  Map? m, a;
  bool asked = false, sure = false, busy = false;
  int saving = 0;                                // answers from before a change are dropped
  String get q => '?device=${Uri.encodeQueryComponent(widget.host)}';
  @override
  Duration get every => const Duration(seconds: 4);
  @override
  Future<void> poll() async {
    final n = saving;
    final r = await Future.wait<dynamic>([s.api.get('/api/maintenance$q', quiet: true), s.api.get('/api/arrival$q', quiet: true)]);
    if (!mounted || n != saving || busy) return;
    setState(() { asked = true; if (r[0] is Map) m = r[0]; if (r[1] is Map) a = r[1]; });
  }

  Future<void> save(bool restart, Map<String, dynamic> body) async {
    saving++;
    setState(() => busy = true);
    final r = await s.api.put('/api/${restart ? 'maintenance' : 'arrival'}$q', {...body, 'tz': s.tz});
    if (!mounted) return;
    saving++;
    setState(() { busy = false; if (r is Map) { restart ? m = r : a = r; } });
  }

  Future<void> restartNow() async {
    if (!sure) return setState(() => sure = true);
    setState(() { sure = false; busy = true; });
    final r = await s.api.post('/api/maintenance/restart$q');
    if (mounted) setState(() { busy = false; if (r is Map) m = r; });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.w.device(widget.host);
    return _Col([
      _H(d.name),
      if (m == null) asked ? const _Lead("Couldn't load its restart settings.") : const _Rows([_Row('Loading…', lead: Spinner())])
      else ..._restart(context, m!),
      if (a != null) ..._arrival(context, a!),
      if (d.online) _Btn('Change Wi-Fi', ghost: true, onTap: () => widget.w.changeWifi(widget.host)),
      if (!d.primary) _Btn('Remove from the app', ghost: true, color: context.c.heart, onTap: () => widget.w.go('remove', widget.host)),
    ]);
  }

  Widget _switch(String name, bool on, void Function(bool)? onChanged) =>
      Semantics(label: name, child: Switch(value: on, onChanged: onChanged));

  List<Widget> _restart(BuildContext context, Map m) {
    final on = m['enabled'] == true, autos = m['autos'] as List? ?? [], last = m['last'] as Map?;
    const steps = {'reaching': 'Waiting for a connection…', 'restarting': 'Restarting…', 'starting': 'Waiting for it to come back…', 'clock': 'Checking its clock…'};
    return [
      _Rows([
        _Row('Restart every night', sub: on && m['next'] != null ? 'Next: ${whenText(m['next'])}' : 'Keeps it from hanging after a few days',
            trail: _switch('Restart every night', on, busy ? null : (v) => save(true, {'enabled': v}))),
        if (on) _Row('Time', sub: "Waits while it's playing or an alarm is near", trail: _Pill('${m['time']}', onTap: () async {
          final t = await pickTime(context, '${m['time']}');
          if (t != null && t != m['time'] && mounted) save(true, {'time': t});
        })),
        _Row('Restart when it hangs', sub: autos.isNotEmpty ? 'Last time: ${whenText(autos.last['at'])}' : "Day or night, even while it says it's playing",
            trail: _switch('Restart when it hangs', m['auto'] == true, busy ? null : (v) => save(true, {'auto': v}))),
      ]),
      if (m['running'] == true) _Rows([_Row(steps[m['step']] ?? 'Restarting…', sub: 'Takes a few minutes. You can close this.', lead: const Spinner())])
      else ...[
        if (last != null) _Info('Last restart, ${whenText(last['at'])}: ${last['msg']}', kind: last['ok'] == true ? _Kind.ok : _Kind.danger),
        _Btn(sure ? 'Tap again to restart: the sound stops for a few minutes' : 'Restart now', ghost: true, onTap: busy ? null : restartNow),
      ],
    ];
  }

  Widget _drop(String name, String value, List<(String, String)> options, void Function(String) onPick) => Semantics(
        label: name, child: Container(
          constraints: const BoxConstraints(maxWidth: 170), padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(100), border: Border.all(color: context.c.border)),
          child: DropdownButton<String>(
            value: value, isExpanded: true, underline: const SizedBox(), dropdownColor: context.c.surface2, menuMaxHeight: 420,
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: context.c.text),
            items: [for (final (v, t) in options) DropdownMenuItem(value: v, child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis))],
            onChanged: busy ? null : (v) { if (v != null && v != value) onPick(v); },
          )));

  List<Widget> _arrival(BuildContext context, Map a) {
    final place = '${a['place'] ?? ''}', places = (a['places'] as List? ?? []).cast<Map>();
    String zone(String id) => '${places.where((x) => x['id'] == id).firstOrNull?['name'] ?? id}';
    final arrive = a['on_arrive'] == true, leave = a['off_leave'] == true;
    final p = a['presence'] as Map?, ok = p?['ok'] == true, last = a['last'] as Map?, st = a['station'] as Map?;
    final backup = '${st?['url'] ?? ''}';
    final where = p == null ? "Home Assistant hasn't reported where you are yet, so nothing happens by itself."
        : !ok ? 'Home Assistant stopped reporting where you are (last: ${whenText(p['at'])}).'
        : "Home Assistant says you're ${p['place'] == 'not_home' ? 'away' : 'at ${zone('${p['place']}')}'}.";
    Widget time(String k) => _Pill('${a[k]}', onTap: () async {
          final t = await pickTime(context, '${a[k]}');
          if (t != null && t != a[k] && mounted) save(false, {k: t});
        });
    return [
      _Rows([
        _Row('Location', sub: place.isEmpty ? 'Where is this speaker?' : 'This speaker only follows this place',
            trail: _drop('Location', place, [if (place.isEmpty) ('', 'Choose…'), for (final x in places) ('${x['id']}', '${x['name']}'),
              if (place.isNotEmpty && places.every((x) => x['id'] != place)) (place, place)], (v) => save(false, {'place': v}))),
        _Row('Play when I arrive', sub: place.isEmpty ? 'Choose the location first' : 'At ${zone(place)}: the last station, starting quietly',
            trail: _switch('Play when I arrive', arrive, busy || place.isEmpty ? null : (v) => save(false, {'on_arrive': v}))),
        _Row('Switch off when I leave', sub: place.isEmpty ? 'Choose the location first' : '${a['leave_after']} minutes after everybody has left ${zone(place)}',
            trail: _switch('Switch off when I leave', leave, busy || place.isEmpty ? null : (v) => save(false, {'off_leave': v}))),
        if (arrive) ...[
          _Row('Volume', trail: SizedBox(width: 190, child: _VolumeSetting(key: ValueKey(a['volume']), value: (a['volume'] as num).toInt(),
              onSet: (v) => save(false, {'volume': v})))),
          _Row('Not between', sub: 'Quiet hours', trail: Column(children: [time('quiet_from'), const SizedBox(height: 6), time('quiet_to')])),
          _Row('Backup station', sub: "If the last one won't play", trail: _drop('Backup station', backup, [
            ('', 'Presets'), if (backup.isNotEmpty) (backup, '${st!['name']}'),
            for (final f in {for (final f in s.favorites) f.url: f}.values) if (f.url != backup) (f.url, f.name),
          ], (v) {
            final f = s.favorites.where((f) => f.url == v).firstOrNull;
            save(false, {'station': f?.brief ?? {}});
          })),
        ],
      ]),
      if (arrive || leave) _Info(where, kind: ok ? _Kind.ok : _Kind.danger),
      if (last != null) _Info('${whenText(last['at'])}: ${last['msg']}', kind: last['ok'] == true ? _Kind.ok : _Kind.danger),
      if (arrive) _Btn(a['running'] == true ? 'Starting…' : 'Try it: play as if I arrived', ghost: true, onTap: a['running'] == true || busy ? null : () async {
        final r = await s.api.post('/api/arrival/test$q');
        if (r is Map && mounted) setState(() => this.a = r);
      }),
    ];
  }
}

class _VolumeSetting extends StatefulWidget {
  final int value;
  final void Function(int) onSet;
  const _VolumeSetting({super.key, required this.value, required this.onSet});
  @override
  State<_VolumeSetting> createState() => _VolumeSettingState();
}
class _VolumeSettingState extends State<_VolumeSetting> {
  late double v = widget.value.clamp(1, 100).toDouble();
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Slider(value: v, min: 1, max: 100, semanticFormatterCallback: (x) => 'Volume ${x.round()}',
            onChanged: (x) => setState(() => v = x), onChangeEnd: (x) => widget.onSet(x.round()))),
        SizedBox(width: 28, child: Text('${v.round()}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
      ]);
}

// ── Remove ──
class _Remove extends StatefulWidget {
  final _Wizard w;
  final String host;
  const _Remove(this.w, this.host, {super.key});
  @override
  State<_Remove> createState() => _RemoveState();
}
class _RemoveState extends State<_Remove> {
  bool undo = false, busy = false;
  @override
  Widget build(BuildContext context) {
    final name = widget.w.device(widget.host).name;
    return _Col([
      _H('Remove $name?'),
      const _Lead('It disappears from the app, with its alarms. Its presets stay saved on the server.'),
      _Rows([_Row('Also put back its original settings', sub: "Only when you're giving it away: it restarts and stops working with TouchingSounds.",
          lead: Checkbox(value: undo, onChanged: (v) => setState(() => undo = v ?? false)), onTap: () => setState(() => undo = !undo))]),
      _Btn('Remove $name', danger: true, busy: busy, onTap: busy ? null : () async {
        setState(() => busy = true);
        final s = widget.w.s, r = await s.api.post('/api/setup/remove', {'host': widget.host, 'undo_redirect': undo});
        if (r is! Map) { if (mounted) setState(() => busy = false); return; }
        s.toast(r['undone'] == true ? 'Removed, and its settings are put back' : 'Removed');
        await s.deviceRemoved(widget.host);
        if (mounted) widget.w.restart('speakers');
      }),
      _Btn('Cancel', ghost: true, onTap: busy ? null : widget.w.back),
    ]);
  }
}
