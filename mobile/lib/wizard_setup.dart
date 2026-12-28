part of 'wizard.dart';

// ── Find speakers ──
class _Find extends StatefulWidget {
  final _Wizard w;
  const _Find(this.w, {super.key});
  @override
  State<_Find> createState() => _FindState();
}
class _FindState extends _Polling<_Find> {
  List<Map>? speakers;
  bool sweeping = false;
  @override
  Duration get every => const Duration(seconds: 6);
  @override
  void initState() { widget.w.mode = 'add'; super.initState(); }
  @override
  Future<void> poll() async {
    sweeping = true;
    if (speakers != null && mounted) setState(() {});
    final r = await widget.w.s.api.get('/api/setup/discover', quiet: true);
    if (!mounted) return;
    setState(() { sweeping = false; speakers = r is Map ? (r['speakers'] as List).cast<Map>() : speakers ?? []; });
  }
  @override
  Widget build(BuildContext context) {
    final w = widget.w, all = speakers ?? [];
    final fresh = all.where((x) => x['known'] != true), known = all.where((x) => x['known'] == true).map((x) => x['name']).join(', ');
    return _Col([
      const _H('Looking for speakers'),
      const _Lead('Turn the speaker on. Speakers already on your Wi-Fi show up here by themselves.'),
      _Rows([
        for (final x in fresh) _Row('${x['name']}', lead: const _Ico('speaker'), onTap: () => w.pick(x),
            sub: '${x['type']} · ${x['connection'] == 'ethernet' ? 'on a cable' : 'on ${'${x['wifi'] ?? ''}'.isEmpty ? 'Wi-Fi' : x['wifi']}'}',
            trail: _Pill(x['connection'] == 'ethernet' ? 'Set up' : 'Add', onTap: () => w.pick(x))),
        _Row(speakers == null ? 'Searching your network…' : fresh.isNotEmpty ? 'Still looking…' : 'No new speakers yet',
            sub: known.isEmpty ? '' : 'Already added: $known', lead: speakers == null || sweeping ? const Spinner() : const _Ico('speaker')),
      ]),
      const _Label('Not in the list?'),
      _Rows([
        _Row('Plug it in with a network cable', sub: 'For speakers with a network port. No buttons.', lead: const _Ico('cable'), trail: const _Tag('EASY'), onTap: () => w.go('cable')),
        _Row('No cable: use setup mode', sub: 'We show you which buttons to hold', lead: const _Ico('buttons'), onTap: () => w.go('setupmode')),
      ]),
      _Link('Enter its address instead', () => w.go('address')),
    ]);
  }
}

class _Address extends StatefulWidget {
  final _Wizard w;
  const _Address(this.w, {super.key});
  @override
  State<_Address> createState() => _AddressState();
}
class _AddressState extends State<_Address> {
  final ip = TextEditingController();
  bool busy = false;
  @override
  void dispose() { ip.dispose(); super.dispose(); }
  Future<void> probe() async {
    final host = ip.text.trim();
    if (host.isEmpty || busy) return;
    setState(() => busy = true);
    final s = widget.w.s, r = await s.api.get('/api/setup/probe?host=${Uri.encodeQueryComponent(host)}');
    if (!mounted) return;
    setState(() => busy = false);
    if (r is! Map) return;
    if (r['known'] == true) return s.toast('${r['name']} is already added');
    widget.w.pick(r);
  }
  @override
  Widget build(BuildContext context) => _Col([
        const _H('Its address'),
        const _Lead('Your router\'s app or web page lists it, usually under "connected devices".'),
        const _Label('IP address'),
        TextField(controller: ip, autofocus: true, autocorrect: false, onSubmitted: (_) => probe(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: '192.168.1.60')),
        _Btn(busy ? 'Looking…' : 'Find it', busy: busy, onTap: busy ? null : probe),
      ]);
}

class _NumberedStep extends StatelessWidget {
  final int no;
  final String text;
  final bool now, past;
  final Widget? child;
  const _NumberedStep(this.no, this.text, {this.now = false, this.past = false, this.child});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 26, height: 26, alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: now ? context.c.accent : context.c.surface2),
              child: Text('$no', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: now ? context.c.onAccent : context.c.text))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(text, style: TextStyle(fontSize: 14.5, height: 1.45, color: past ? context.c.dim : context.c.text)),
            if (child != null) Padding(padding: const EdgeInsets.only(top: 10), child: child),
          ])),
        ]));
}

// ── Cable ──
class _Cable extends StatefulWidget {
  final _Wizard w;
  const _Cable(this.w, {super.key});
  @override
  State<_Cable> createState() => _CableState();
}
class _CableState extends _Polling<_Cable> {
  @override
  Duration get every => const Duration(seconds: 5);
  @override
  void initState() { widget.w.mode = 'add'; super.initState(); }
  @override
  Future<void> poll() async {
    final s = widget.w.s, r = await s.api.get('/api/setup/discover', quiet: true);
    if (!mounted || r is! Map) return;
    final x = (r['speakers'] as List).cast<Map>().where((x) => x['known'] != true && s.devices.every((d) => d.id != x['host'])).firstOrNull;
    if (x == null) return;
    stopPolling();
    s.toast('Found ${x['name']}');
    widget.w.pick(x);
  }
  @override
  Widget build(BuildContext context) => const _Col([
        _H('Plug it into your router'),
        _Drawing('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 120" fill="none" stroke-linecap="round" stroke-linejoin="round">'
            '<rect x="14" y="22" width="90" height="76" rx="16" fill="{surface}" stroke="{faint}" stroke-width="2"/>'
            '<circle cx="59" cy="60" r="20" stroke="{faint}" stroke-width="2"/>'
            '<rect x="196" y="46" width="90" height="40" rx="9" fill="{surface}" stroke="{faint}" stroke-width="2"/>'
            '<path d="M214 46l-6-18M268 46l6-18" stroke="{faint}" stroke-width="2"/>'
            '<circle cx="214" cy="66" r="3" fill="{green}"/><circle cx="226" cy="66" r="3" fill="{green}"/>'
            '<path d="M104 74c40 0 46 30 92 0" stroke="{accent}" stroke-width="4"/></svg>',
            'A network cable from the back of the speaker to the router'),
        _Rows([
          _NumberedStep(1, 'Plug a network cable into the back of the speaker and into your router.'),
          _NumberedStep(2, 'Turn the speaker on. It finds the network by itself.'),
        ]),
        _Rows([_Row('Looking for it…', sub: 'Usually under a minute', lead: Spinner())]),
        _Info("You'll unplug the cable again once it's on Wi-Fi."),
      ]);
}

// ── Wi-Fi networks, heard by the speaker itself ──
class _Wifi extends StatefulWidget {
  final _Wizard w;
  const _Wifi(this.w, {super.key});
  @override
  State<_Wifi> createState() => _WifiState();
}
class _WifiState extends State<_Wifi> {
  Map? r;
  bool done = false;
  @override
  void initState() {
    super.initState();
    widget.w.s.api.get('/api/setup/wifi/networks?host=${Uri.encodeQueryComponent(widget.w.host)}').then((x) {
      if (mounted) setState(() { done = true; r = x is Map ? x : null; });
    });
  }
  void choose(Map? n) {
    widget.w.ssid = '${n?['ssid'] ?? ''}';
    widget.w.security = n == null ? 'wpa_or_wpa2' : n['secure'] == true ? '${n['security']}' : 'none';
    widget.w.go('password');
  }
  @override
  Widget build(BuildContext context) {
    final w = widget.w, head = _H('Which Wi-Fi should ${w.found?['name'] ?? 'the speaker'} use?');
    if (!done) return _Col([head, const _Rows([_Row('The speaker is listening for networks…', lead: Spinner())])]);
    return _Col([
      head,
      _Lead(r != null ? 'These are the networks the speaker can hear.' : "The speaker couldn't scan. You can type the name instead."),
      _Rows([
        for (final n in (r?['networks'] as List? ?? []).cast<Map>()) _Row('${n['ssid']}', onTap: () => choose(n),
            sub: n['ssid'] == r!['current'] ? 'Connected now' : '', lead: _Signal((n['signal'] as num?)?.toInt() ?? -100),
            trail: n['secure'] == true ? TsIcon('lock', size: 17, color: context.c.dim) : null),
        _Row('Other network…', lead: const _Ico('plus'), onTap: () => choose(null)),
      ]),
      if (w.mode == 'change') const _Info('The speaker keeps its current Wi-Fi and remembers this one too. It joins whichever it can reach first, so this is how you prepare for a new router.'),
    ]);
  }
}
class _Signal extends StatelessWidget {
  final int db;
  const _Signal(this.db);
  @override
  Widget build(BuildContext context) {
    final n = db > -55 ? 4 : db > -65 ? 3 : db > -75 ? 2 : 1;
    return Semantics(label: 'Signal $n of 4', child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (i, h) in [6.0, 9.0, 12.0, 16.0].indexed) Container(width: 4, height: h, margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(1), color: i < n ? context.c.text : context.c.hover)),
    ]));
  }
}

class _Password extends StatefulWidget {
  final _Wizard w;
  const _Password(this.w, {super.key});
  @override
  State<_Password> createState() => _PasswordState();
}
class _PasswordState extends State<_Password> {
  final name = TextEditingController(), pass = TextEditingController();
  bool busy = false;
  late final bool typed = widget.w.ssid.isEmpty;
  @override
  void dispose() { name.dispose(); pass.dispose(); super.dispose(); }

  Future<void> join() async {
    final w = widget.w, s = w.s, open = w.security == 'none', ssid = typed ? name.text.trim() : w.ssid;
    if (busy) return;
    if (ssid.isEmpty) return s.toast('Type the Wi-Fi name', error: true);
    if (!open && pass.text.length < 8) return s.toast('Wi-Fi passwords are at least 8 characters', error: true);
    setState(() => busy = true);
    final r = await s.api.post('/api/setup/wifi/join', {'host': w.host, 'ssid': ssid, 'password': open ? '' : pass.text, 'security': w.security});
    if (!mounted) return;
    setState(() => busy = false);
    if (r is! Map) return;
    w.ssid = ssid;
    if (w.mode == 'change') return w.go('wifisaved', r['joined'] == true);
    if (r['joined'] == true && r['ip'] != null) {
      s.toast('On $ssid. You can unplug the cable.');
      return w.takeover('${r['ip']}');
    }
    w.go('unplug');
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.w.security == 'none';
    return _Col([
      _H(typed ? 'Your Wi-Fi' : 'Password for "${widget.w.ssid}"'),
      const _Lead("It's the password your phone uses for this Wi-Fi, often printed on the router."),
      if (typed) ...[const _Label('Wi-Fi name'), TextField(controller: name, autocorrect: false, enableSuggestions: false, maxLength: 32,
          decoration: const InputDecoration(counterText: ''))],
      if (!open) ...[const _Label('Wi-Fi password'), _PassField(pass, onDone: join)],
      const _Info('The password goes straight to the speaker. TouchingSounds never stores it.', kind: _Kind.ok, icon: 'lock'),
      _Btn(busy ? 'Connecting… up to 40 seconds' : 'Connect the speaker', busy: busy, onTap: busy ? null : join),
    ]);
  }
}

class _BigCheck extends StatelessWidget {
  const _BigCheck();
  @override
  Widget build(BuildContext context) => Center(child: Container(width: 76, height: 76, alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: context.c.green.withValues(alpha: .18)), child: TsIcon('check', size: 38, color: context.c.green)));
}

class _WifiSaved extends StatelessWidget {
  final _Wizard w;
  final bool joined;
  const _WifiSaved(this.w, this.joined, {super.key});
  @override
  Widget build(BuildContext context) => _Col([
        const _BigCheck(),
        _H(joined ? '${w.found?['name']} is on "${w.ssid}"' : '${w.found?['name']} knows "${w.ssid}" now', center: true),
        _Lead(joined ? 'Nothing else to do.' : "It stays on its current Wi-Fi for now and moves over when that one's gone, for example when you swap the router.", center: true),
        _Btn('Done', onTap: () => w.restart('speakers')),
      ]);
}

class _Unplug extends StatefulWidget {
  final _Wizard w;
  const _Unplug(this.w, {super.key});
  @override
  State<_Unplug> createState() => _UnplugState();
}
class _UnplugState extends _Polling<_Unplug> {
  final started = DateTime.now();
  bool failed = false;
  @override
  Duration get every => const Duration(seconds: 5);
  @override
  Future<void> poll() async {
    final w = widget.w;
    final r = await w.s.api.get('/api/setup/find?device_id=${Uri.encodeQueryComponent('${w.found?['deviceID'] ?? ''}')}', quiet: true);
    if (!mounted) return;
    if (r is Map && '${r['host'] ?? ''}'.isNotEmpty && r['connection'] == 'wifi') { stopPolling(); return w.takeover('${r['host']}'); }
    if (DateTime.now().difference(started).inSeconds > 150) { stopPolling(); setState(() => failed = true); }
  }
  @override
  Widget build(BuildContext context) => _Col([
        const _H('Now unplug the cable'),
        _Lead('Leave the power on. ${widget.w.found?['name']} should join "${widget.w.ssid}" within a minute.'),
        if (!failed) const _Rows([_Row('Waiting for it on Wi-Fi…', lead: Spinner())])
        else ...[
          _Info('It didn\'t join "${widget.w.ssid}". The password may be wrong. Plug the cable back in and try again.', kind: _Kind.danger),
          _Btn('Try again', onTap: () => widget.w.restart('find')),
        ],
      ]);
}

// ── Setup mode: the buttons as they sit on the speaker ──
// Key boxes are [label, x, y, width, height] in the drawing's own units.
class _Model {
  final String id, name, title, after, light;
  final List<String> hold;
  final double w, h;
  final bool check, round;
  final List<(String, double, double)> caps;
  final List<(double, double, double)> seps;               // x, from y, to y
  final List<(String, double, double, double, double)> keys;
  const _Model(this.id, this.name, {this.title = '', this.after = '', this.light = '', this.hold = const [], this.w = 300, this.h = 150,
      this.check = false, this.round = false, this.caps = const [], this.seps = const [], this.keys = const []});
}
const _keys20 = [('1', 24.0, 22.0, 52.0, 42.0), ('2', 84.0, 22.0, 52.0, 42.0), ('3', 144.0, 22.0, 52.0, 42.0),
  ('4', 24.0, 76.0, 52.0, 42.0), ('5', 84.0, 76.0, 52.0, 42.0), ('6', 144.0, 76.0, 52.0, 42.0), ('+', 226.0, 22.0, 48.0, 42.0), ('−', 226.0, 76.0, 48.0, 42.0)];
const _hold10 = 'Keep holding for 10 seconds, then let go.', _title20 = 'Hold 1 and − together';
const _models = [
  _Model('st20', 'SoundTouch 20', title: _title20, hold: ['1', '−'], after: _hold10, light: 'Wait until the Wi-Fi light is solid amber',
      caps: [('PRESETS', 110, 134), ('VOLUME', 250, 134)], seps: [(212, 22, 118)], keys: _keys20),
  _Model('st30', 'SoundTouch 30', check: true, title: _title20, hold: ['1', '−'], after: _hold10, light: 'Wait until the Wi-Fi light is solid amber',
      caps: [('PRESETS', 110, 134), ('VOLUME', 250, 134)], seps: [(212, 22, 118)], keys: _keys20),
  _Model('st10', 'SoundTouch 10', check: true, title: _title20, hold: ['1', '−'], after: _hold10, light: 'Wait until the Wi-Fi light is amber',
      w: 320, h: 100, caps: [('PRESETS', 116, 84), ('VOLUME', 270, 84)], seps: [(234, 24, 66)],
      keys: [('1', 14, 24, 32, 42), ('2', 50, 24, 32, 42), ('3', 86, 24, 32, 42), ('4', 122, 24, 32, 42), ('5', 158, 24, 32, 42), ('6', 194, 24, 32, 42), ('−', 244, 24, 30, 42), ('+', 278, 24, 30, 42)]),
  _Model('st300', 'SoundTouch 300 soundbar', title: 'On the remote: SoundTouch, then hold 9', hold: ['SoundTouch', '9'],
      after: 'Press SoundTouch, then hold 9 until all the lights flash.', light: 'Wait until the Wi-Fi light is amber', w: 170, h: 250, round: true, caps: [('REMOTE', 85, 234)],
      keys: [('SoundTouch', 30, 18, 110, 34), ('1', 30, 66, 32, 32), ('2', 69, 66, 32, 32), ('3', 108, 66, 32, 32), ('4', 30, 106, 32, 32), ('5', 69, 106, 32, 32), ('6', 108, 106, 32, 32),
        ('7', 30, 146, 32, 32), ('8', 69, 146, 32, 32), ('9', 108, 146, 32, 32), ('0', 69, 186, 32, 32)]),
  _Model('adapter', 'Link Adapter', check: true, title: 'Hold the Control button on the back', hold: ['Control'],
      after: 'About 10 seconds, until the light flashes once.', light: 'Wait until the light is solid amber', h: 110, caps: [('BACK', 150, 92)], keys: [('Control', 110, 26, 80, 46)]),
  _Model('other', 'Other…'),
];

class _Keypad extends CustomPainter {
  final _Model m;
  final Tc c;
  _Keypad(this.m, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / m.w);
    final line = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = c.border;
    final body = RRect.fromLTRBR(1, 1, m.w - 1, m.h - 1, Radius.circular(m.round ? 40 : 18));
    canvas.drawRRect(body, Paint()..color = c.surface2);
    canvas.drawRRect(body, line);
    for (final (x, a, b) in m.seps) { canvas.drawLine(Offset(x, a), Offset(x, b), line); }
    void text(String t, double x, double y, double size, Color color) {
      final p = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color)))..layout();
      p.paint(canvas, Offset(x - p.width / 2, y - p.height / 2));
    }
    for (final (t, x, y, w, h) in m.keys) {
      final on = m.hold.contains(t), r = RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(h / 3 < 10 ? h / 3 : 10));
      canvas.drawRRect(r, Paint()..color = on ? c.accent : c.surface);
      canvas.drawRRect(r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = on ? c.accent : c.faint);
      text(t, x + w / 2, y + h / 2, t.length > 2 ? 12.5 : 16, on ? c.onAccent : c.dim);
    }
    for (final (t, x, y) in m.caps) { text(t, x, y, 9.5, c.faint); }
  }
  @override
  bool shouldRepaint(_Keypad old) => old.m != m || old.c != c;
}

class _SetupMode extends StatefulWidget {
  final _Wizard w;
  const _SetupMode(this.w, {super.key});
  @override
  State<_SetupMode> createState() => _SetupModeState();
}
class _SetupModeState extends State<_SetupMode> {
  Timer? timer;
  int? left;
  @override
  void initState() { super.initState(); widget.w.mode = 'add'; }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }
  void countdown() {
    timer?.cancel();
    setState(() => left = 10);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => left = left! - 1);
      if (left == 0) { t.cancel(); HapticFeedback.vibrate(); }
    });
  }
  @override
  Widget build(BuildContext context) {
    final w = widget.w, c = context.c, m = _models.firstWhere((m) => m.id == w.model);
    final chips = _Chips([for (final x in _models) x.name], m.name, (n) {
      timer?.cancel();
      setState(() { left = null; w.model = _models.firstWhere((x) => x.name == n).id; });
    });
    if (m.id == 'other') {
      return _Col([chips, const _H("Look up your model's steps"),
        const _Lead('Every SoundTouch has its own button combination. Bose\'s support page for your model lists it under "Resetting your product" or "Setting up Wi-Fi".'),
        _Btn('Open Bose support', ghost: true, onTap: () => launchUrl(Uri.parse('https://support.bose.com/'), mode: LaunchMode.externalApplication)),
        _Btn('The Wi-Fi light is amber', onTap: () => w.go('handover'))]);
    }
    return _Col([
      chips, _H(m.title),
      CardBox(child: Column(children: [
        Semantics(image: true, label: '${m.name} buttons, with ${m.hold.join(' and ')} highlighted',
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: m.w + 20), child: AspectRatio(aspectRatio: m.w / m.h, child: CustomPaint(painter: _Keypad(m, c))))),
        const SizedBox(height: 16),
        Row(children: [
          SizedBox(width: 76, height: 76, child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(value: (left ?? 10) / 10, strokeWidth: 7, color: c.accent, backgroundColor: c.hover),
            Center(child: Text('${left ?? 10}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
          ])),
          const SizedBox(width: 16),
          Expanded(child: left == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(m.after, style: TextStyle(height: 1.45, color: c.dim)), _Link('Start the countdown', countdown)])
              : Text(left == 0 ? 'Let go now.' : 'Keep holding…', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        ]),
        if (m.check) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Drawing not yet checked against a real unit: go by the labels on your speaker.', style: TextStyle(fontSize: 13, color: c.faint))),
      ])),
      _Rows([_Row(m.light, lead: Container(width: 14, height: 14, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF2A33A), boxShadow: [BoxShadow(color: Color(0xFFF2A33A), blurRadius: 12)])))]),
      _Info('This resets the speaker: its old Wi-Fi, presets and Spotify login are cleared. Does it have a network port?', kind: _Kind.danger,
          action: _Link('Use a cable instead', () => w.go('cable'))),
      _Btn('The light is amber', onTap: () => w.go('handover')),
    ]);
  }
}

String speakerXml(String ssid, String pass) {
  String x(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s).replaceAll("'", '&apos;');
  return '<addWirelessProfile timeout="30"><profile ssid="${x(ssid)}" password="${x(pass)}" '
      'securityType="${pass.isEmpty ? 'none' : 'wpa_or_wpa2'}"></profile></addWirelessProfile>';
}

/// The Wi-Fi details from here to the speaker, over the speaker's own network.
class _Handover extends StatefulWidget {
  final _Wizard w;
  const _Handover(this.w, {super.key});
  @override
  State<_Handover> createState() => _HandoverState();
}
class _HandoverState extends State<_Handover> {
  late final name = TextEditingController(text: widget.w.ssid), pass = TextEditingController();
  int step = 1;
  bool busy = false;
  @override
  void dispose() { name.dispose(); pass.dispose(); super.dispose(); }

  Future<void> send(String path, String xml, int next) async {
    final s = widget.w.s;
    setState(() => busy = true);
    var ok = false;
    try { final code = await Native.speakerPost(path, xml); ok = code >= 200 && code < 300; } catch (_) {}
    if (!mounted) return;
    setState(() { busy = false; if (ok) step = next; });
    if (!ok) s.toast("The speaker didn't answer. Is this device on its “Bose SoundTouch …” Wi-Fi?", error: true);
  }
  void give() {
    final s = widget.w.s, ssid = name.text.trim();
    if (ssid.isEmpty) return s.toast('Type your Wi-Fi name', error: true);
    if (pass.text.isNotEmpty && pass.text.length < 8) return s.toast('Wi-Fi passwords are at least 8 characters', error: true);
    widget.w.ssid = ssid;
    send('/addWirelessProfile', speakerXml(ssid, pass.text), 2);
  }

  @override
  Widget build(BuildContext context) => _Col([
        const Align(alignment: Alignment.centerLeft, child: _Tag('TRY IT', warn: true)),
        _H('Give it your Wi-Fi from ${widget.w.s.phoneName.toLowerCase()}'),
        const _Label('Your Wi-Fi name'),
        TextField(controller: name, autocorrect: false, enableSuggestions: false, maxLength: 32, decoration: const InputDecoration(counterText: '')),
        const _Label('Wi-Fi password'),
        _PassField(pass),
        _Rows([
          _NumberedStep(1, 'In this device\'s Wi-Fi settings, join the network called "Bose SoundTouch …", then come back here.', now: step == 1, past: step > 1,
              child: step == 1 ? _Btn("I'm on the speaker's Wi-Fi", busy: busy, onTap: busy ? null : give) : null),
          _NumberedStep(2, 'Tell it to connect.', now: step == 2, past: step > 2,
              child: step == 2 ? _Btn('Connect it', busy: busy, onTap: busy ? null : () => send('/setup', '<setupState state="SETUP_WIFI_LEAVE" />', 3)) : null),
          _NumberedStep(3, 'Switch this device back to your own Wi-Fi.', now: step == 3,
              child: step == 3 ? _Btn('Find the speaker', onTap: () => widget.w.restart('find')) : null),
        ]),
        const _Info("Didn't work? Bose's SoundTouch app can do this step too. Once the speaker is on your Wi-Fi, come back and tap Add a speaker."),
      ]);
}

// ── The server connects it; name and presets meanwhile ──
class _Takeover extends StatefulWidget {
  final _Wizard w;
  const _Takeover(this.w, {super.key});
  @override
  State<_Takeover> createState() => _TakeoverState();
}
class _TakeoverState extends _Polling<_Takeover> {
  _Wizard get w => widget.w;
  late final others = w.s.devices.where((d) => d.id != w.job!['host']).toList();
  late String from = (others.where((d) => d.id == w.s.deviceId).firstOrNull ?? others.firstOrNull)?.id ?? '';
  late final name = TextEditingController(text: RegExp('^Bose SoundTouch', caseSensitive: false).hasMatch('${w.job!['name']}') ? '' : '${w.job!['name'] ?? ''}');
  bool busy = false;
  @override
  Duration get every => const Duration(seconds: 3);
  @override
  void dispose() { name.dispose(); super.dispose(); }
  @override
  Future<void> poll() async {
    if (w.job!['state'] != 'running') return;
    final j = await w.s.api.get('/api/setup/jobs/${w.job!['id']}', quiet: true);
    if (j is Map && mounted) setState(() => w.job = j);
  }
  Future<void> finish() async {
    setState(() => busy = true);
    final r = await w.s.api.post('/api/setup/finish', {'host': w.job!['host'], 'name': name.text.trim(), 'copy_presets_from': from});
    if (!mounted) return;
    setState(() => busy = false);
    if (r is! Map) return;
    final copied = (r['copied'] as num?) ?? 0;
    w.finished = {...r, 'wifi': w.job!['wifi'], 'presets': copied > 0 ? '$copied copied from ${from.isEmpty ? 'another speaker' : w.device(from).name}' : 'Kept its own'};
    w.go('test');
  }
  @override
  Widget build(BuildContext context) {
    final j = w.job!, c = context.c, state = j['state'], wifi = '${j['wifi'] ?? ''}';
    Widget mark(String st) => switch (st) {
      'active' => const Spinner(size: 26),
      'done' => Container(width: 26, height: 26, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.green), child: const TsIcon('check', size: 16, color: Color(0xFF08200D))),
      'failed' => Container(width: 26, height: 26, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.red), child: const Text('!', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white))),
      _ => Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: c.border))),
    };
    return _Col([
      const _H('Almost there. Leave it to us.'),
      _Rows([
        _Row(wifi.isNotEmpty ? 'On Wi-Fi' : 'Found it', sub: wifi.isNotEmpty ? 'Joined "$wifi"' : '', lead: mark('done')),
        for (final x in (j['steps'] as List? ?? []).cast<Map>()) _Row('${x['label']}', sub: '${x['detail'] ?? ''}', lead: mark('${x['state']}')),
      ]),
      const _Label('Meanwhile: what should we call it?'),
      TextField(controller: name, maxLength: 60, onChanged: (_) => setState(() {}), decoration: const InputDecoration(counterText: '', hintText: 'Kitchen')),
      _Chips(const ['Kitchen', 'Bedroom', 'Living room', 'Office', "Kids' room", 'Bathroom'], name.text, (n) => setState(() => name.text = n)),
      const _Label('Its six preset buttons'),
      DropdownButtonFormField<String>(initialValue: from, isExpanded: true, dropdownColor: c.surface2, items: [
        for (final d in others) DropdownMenuItem(value: d.id, child: Text('Same as ${d.name}', overflow: TextOverflow.ellipsis)),
        const DropdownMenuItem(value: '', child: Text("Keep what's on it")),
      ], onChanged: (v) => setState(() => from = v ?? '')),
      if (state == 'failed') _Btn('Try again', onTap: () => w.takeover('${j['host']}'))
      else _Btn(busy ? 'Starting a test sound…' : state == 'done' ? 'Continue' : 'Continue when ready…', busy: busy, onTap: state == 'done' && !busy ? finish : null),
    ]);
  }
}

class _Test extends StatefulWidget {
  final _Wizard w;
  final String note;
  const _Test(this.w, this.note, {super.key});
  @override
  State<_Test> createState() => _TestState();
}
class _TestState extends State<_Test> {
  bool busy = false;
  Future<void> louder() async {
    setState(() => busy = true);
    final r = await widget.w.s.api.post('/api/setup/test', {'host': widget.w.job!['host'], 'louder': true});
    if (!mounted) return;
    final status = r is Map ? '${r['playStatus'] ?? ''}' : '';
    widget.w.replace('test', r is! Map ? "The speaker didn't answer. Check that it's switched on, then try again."
        : r['source'] == 'LOCAL_INTERNET_RADIO' && RegExp('PLAY|BUFFER').hasMatch(status)
            ? 'The speaker says it is playing. Check its volume buttons and that nothing is plugged into AUX.'
            : 'The speaker reports "${status.isEmpty ? r['source'] : status}". Give it a few seconds, then try again.');
  }
  @override
  Widget build(BuildContext context) {
    final f = widget.w.finished!;
    return _Col([
      const _Drawing('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 150" fill="none" stroke-linecap="round">'
          '<rect x="62" y="40" width="76" height="76" rx="18" fill="{surface}" stroke="{faint}" stroke-width="2"/>'
          '<circle cx="100" cy="78" r="20" stroke="{dim}" stroke-width="2.5"/><circle cx="100" cy="78" r="6" fill="{accent}"/>'
          '<path d="M152 52a40 40 0 0 1 0 52M168 38a60 60 0 0 1 0 80M48 52a40 40 0 0 0 0 52M32 38a60 60 0 0 0 0 80" stroke="{accent}" stroke-width="3"/></svg>',
          'Sound waves coming from the speaker'),
      _H('Do you hear music from ${f['name']}?', center: true),
      _Lead("We're playing ${f['playing']} at a low volume, so you can check it's the right speaker.", center: true),
      if (widget.note.isNotEmpty) _Info(widget.note),
      _Btn('Yes, I hear it', onTap: () => widget.w.go('done')),
      _Btn(busy ? 'Trying again, louder…' : 'No, nothing yet', ghost: true, busy: busy, onTap: busy ? null : louder),
      const _Lead('"No" plays it again, louder, and checks what the speaker reports.', center: true),
    ]);
  }
}

class _Done extends StatelessWidget {
  final _Wizard w;
  const _Done(this.w, {super.key});
  @override
  Widget build(BuildContext context) {
    final f = w.finished!, wifi = '${f['wifi'] ?? ''}', type = '${f['type'] ?? ''}';
    Widget kv(String k, String v) => _Row(k, trail: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 230), child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))));
    return _Col([
      const SizedBox(height: 6), const _BigCheck(),
      _H('${f['name']} is ready', center: true),
      const _Lead("It plays any radio station, its six buttons work, and it's in the speaker picker.", center: true),
      _Rows([kv('Model', type.isEmpty ? '—' : type), if (wifi.isNotEmpty) kv('Wi-Fi', wifi), kv('Presets', '${f['presets']}')]),
      _Info("Tip: in your router's settings, give ${f['name']} a fixed address, so the server always finds it."),
      _Btn('Play something on ${f['name']}', onTap: () async {
        final s = w.s, host = '${w.job!['host']}';
        Navigator.of(context).pop();
        await s.loadDevices();
        await s.selectDevice(host);
      }),
      _Btn('Add another speaker', ghost: true, onTap: () => w.restart('find')),
    ]);
  }
}
