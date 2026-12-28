import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'native.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

part 'wizard_settings.dart';
part 'wizard_setup.dart';

/// Speakers: settings, add one, change its Wi-Fi, remove it. Three ways in, easiest
/// first: already on Wi-Fi, on a cable, or setup mode. The server does the rest.
void openWizard(BuildContext context, Store s, {bool find = false}) {
  final w = _Wizard(s, find ? 'find' : 'speakers');
  final wide = MediaQuery.sizeOf(context).width >= 600;
  final Future<void> done = wide
      ? showDialog(context: context, barrierDismissible: false, builder: (ctx) => Dialog(
          backgroundColor: ctx.c.bg, clipBehavior: Clip.antiAlias, insetPadding: const EdgeInsets.all(20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: ctx.c.border)),
          child: SizedBox(width: 480, height: 860, child: _WizardView(w))))
      : Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _WizardView(w)));
  done.whenComplete(() { w.dispose(); s.loadDevices(); });
}

typedef _Step = ({String name, Object? arg, int no});

/// Where the wizard is, and what it knows so far.
class _Wizard extends ChangeNotifier {
  final Store s;
  _Wizard(this.s, String first) { go(first); }
  final stack = <_Step>[];
  int _no = 0;
  bool gone = false;
  Map? found, job, finished;
  String host = '', ssid = '', security = 'wpa_or_wpa2', mode = 'add', model = 'st20';

  _Step get now => stack.last;
  void go(String name, [Object? arg]) { FocusManager.instance.primaryFocus?.unfocus(); stack.add((name: name, arg: arg, no: ++_no)); tell(); }
  void replace(String name, [Object? arg]) { stack.removeLast(); go(name, arg); }
  void restart(String name, [Object? arg]) { stack.clear(); go(name, arg); }
  bool back() {
    if (stack.length < 2) return false;
    stack.removeLast();
    tell();
    return true;
  }
  void tell() { if (!gone) notifyListeners(); }
  @override
  void dispose() { gone = true; super.dispose(); }

  Device device(String id) => s.devices.where((d) => d.id == id).firstOrNull ?? Device({'id': id, 'name': id});
  void changeWifi(String h) {
    mode = 'change'; host = h; found = {'host': h, 'name': device(h).name};
    go('wifi');
  }
  void pick(Map x) {
    found = x; host = '${x['host']}';
    if (x['connection'] == 'ethernet') { go('wifi'); } else { takeover(host); }
  }
  Future<void> takeover(String h) async {
    host = h;
    final r = await s.api.post('/api/setup/add', {'host': h});
    if (r is! Map || gone) return;
    job = r;
    restart('takeover');
  }
}

const _noBack = {'speakers', 'wifisaved', 'unplug', 'takeover', 'test', 'done'};

class _WizardView extends StatelessWidget {
  final _Wizard w;
  const _WizardView(this.w);

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: w, builder: (context, _) {
        final step = w.now, key = ValueKey(step.no), canBack = w.stack.length > 1 && !_noBack.contains(step.name);
        final change = w.mode == 'change';
        final (title, body) = switch (step.name) {
          'speakers' => ('Speakers', _Speakers(w, key: key)),
          'speaker' => ('Speaker', _Speaker(w, step.arg as String, key: key)),
          'remove' => ('Remove', _Remove(w, step.arg as String, key: key)),
          'find' => ('Add a speaker', _Find(w, key: key)),
          'address' => ('Add a speaker', _Address(w, key: key)),
          'cable' => ('Step 1 of 3 · Cable', _Cable(w, key: key)),
          'wifi' => (change ? 'Change Wi-Fi' : 'Step 2 of 3 · Wi-Fi', _Wifi(w, key: key)),
          'password' => (change ? 'Change Wi-Fi' : 'Step 2 of 3 · Wi-Fi', _Password(w, key: key)),
          'wifisaved' => ('Change Wi-Fi', _WifiSaved(w, step.arg == true, key: key)),
          'unplug' => ('Step 2 of 3 · Wi-Fi', _Unplug(w, key: key)),
          'setupmode' => ('Step 1 of 3 · Setup mode', _SetupMode(w, key: key)),
          'handover' => ('Step 2 of 3 · Wi-Fi', _Handover(w, key: key)),
          'takeover' => ('Step 3 of 3 · Setting it up', _Takeover(w, key: key)),
          'test' => ('Test sound', _Test(w, '${step.arg ?? ''}', key: key)),
          _ => ('', _Done(w, key: key)),
        };
        return PopScope(
          canPop: !canBack,
          onPopInvokedWithResult: (did, _) { if (!did) w.back(); },
          child: Scaffold(
            backgroundColor: context.c.bg,
            body: SafeArea(child: Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(20, 14, 14, 8), child: Row(children: [
                if (canBack) Padding(padding: const EdgeInsets.only(right: 12),
                    child: RoundBtn('back', label: 'Back', size: 44, color: context.c.surface, onTap: w.back)),
                Expanded(child: Text(title.toUpperCase(),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: context.c.dim))),
                RoundBtn('close', label: 'Close', size: 44, color: context.c.surface, onTap: () => Navigator.of(context).pop()),
              ])),
              Expanded(child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: body)),
            ])),
          ),
        );
      });
}

// ── Building blocks ──

/// A screen of the wizard that asks the server something again and again.
abstract class _Polling<T extends StatefulWidget> extends State<T> {
  Timer? _t;
  bool _busy = false;
  Duration get every;
  Future<void> poll();
  @override
  void initState() { super.initState(); _run(); _t = Timer.periodic(every, (_) => _run()); }
  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    try { await poll(); } finally { _busy = false; }
  }
  void stopPolling() => _t?.cancel();
  @override
  void dispose() { _t?.cancel(); super.dispose(); }
}

class _Col extends StatelessWidget {
  final List<Widget> children;
  const _Col(this.children);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in children.indexed) ...[if (i > 0) const SizedBox(height: 14), x],
      ]);
}

class _H extends StatelessWidget {
  final String text;
  final bool center;
  const _H(this.text, {this.center = false});
  @override
  Widget build(BuildContext context) => Semantics(header: true, child: Text(text, textAlign: center ? TextAlign.center : null,
      style: const TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.3)));
}
class _Lead extends StatelessWidget {
  final String text;
  final bool center;
  const _Lead(this.text, {this.center = false});
  @override
  Widget build(BuildContext context) => Text(text, textAlign: center ? TextAlign.center : null,
      style: TextStyle(fontSize: 15, height: 1.45, color: context.c.dim));
}
class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: context.c.dim));
}

class _Btn extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool ghost, danger, busy;
  final Color? color;
  const _Btn(this.text, {required this.onTap, this.ghost = false, this.danger = false, this.busy = false, this.color});
  @override
  Widget build(BuildContext context) {
    final c = context.c, off = onTap == null;
    return Tap(
      onTap: onTap, radius: 16, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      color: off ? c.surface2 : ghost ? c.surface : danger ? c.red : c.accent, border: ghost ? c.border : null,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (busy) const Padding(padding: EdgeInsets.only(right: 10), child: Spinner(size: 20)),
        Flexible(child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
            color: off ? c.dim : color ?? (ghost ? c.text : danger ? Colors.white : c.onAccent)))),
      ]),
    );
  }
}

class _Rows extends StatelessWidget {
  final List<Widget> children;
  const _Rows(this.children);
  @override
  Widget build(BuildContext context) => CardBox(padding: EdgeInsets.zero, child: Column(children: [
        for (final (i, x) in children.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: context.c.border), x],
      ]));
}

class _Row extends StatelessWidget {
  final Widget? lead, trail;
  final String title, sub;
  final VoidCallback? onTap;
  const _Row(this.title, {this.sub = '', this.lead, this.trail, this.onTap});
  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(constraints: const BoxConstraints(minHeight: 60), child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        if (lead != null) ...[lead!, const SizedBox(width: 12)],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: TextStyle(fontSize: 13, height: 1.35, color: context.c.dim))),
        ])),
        if (trail != null) ...[const SizedBox(width: 10), trail!],
      ]),
    ));
    return onTap == null ? row : Material(color: Colors.transparent, child: InkWell(onTap: onTap, child: Semantics(button: true, child: row)));
  }
}

class _Ico extends StatelessWidget {
  final String name;
  const _Ico(this.name);
  @override
  Widget build(BuildContext context) => Container(width: 40, height: 40, alignment: Alignment.center,
      decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(12)),
      child: TsIcon(name, size: 22, color: context.c.dim));
}

class _Pill extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  const _Pill(this.text, {this.onTap});
  @override
  Widget build(BuildContext context) => Tap(onTap: onTap, radius: 100, color: context.c.surface2, border: context.c.border,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)));
}

class _Tag extends StatelessWidget {
  final String text;
  final bool warn;
  const _Tag(this.text, {this.warn = false});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: warn ? context.c.accentSoft : context.c.green.withValues(alpha: .18), borderRadius: BorderRadius.circular(100)),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: warn ? context.c.accentHi : context.c.green)));
}

enum _Kind { info, ok, danger }
class _Info extends StatelessWidget {
  final String text;
  final _Kind kind;
  final String? icon;
  final Widget? action;
  const _Info(this.text, {this.kind = _Kind.info, this.icon, this.action});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: kind == _Kind.danger ? c.red.withValues(alpha: .13) : c.surface, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TsIcon(icon ?? switch (kind) { _Kind.info => 'info', _Kind.ok => 'check', _Kind.danger => 'warn' }, size: 19,
            color: switch (kind) { _Kind.info => c.dim, _Kind.ok => c.green, _Kind.danger => c.red }),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: TextStyle(fontSize: 13.5, height: 1.45, color: kind == _Kind.danger ? c.text : c.dim)),
          ?action,
        ])),
      ]),
    );
  }
}

class _Link extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _Link(this.text, this.onTap);
  @override
  Widget build(BuildContext context) => TextButton(onPressed: onTap, child: Text(text, textAlign: TextAlign.center,
      style: TextStyle(color: context.c.accentHi, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: context.c.accentHi)));
}

class _Chips extends StatelessWidget {
  final List<String> names;
  final String chosen;
  final void Function(String) onPick;
  const _Chips(this.names, this.chosen, this.onPick);
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in names) Tap(
          onTap: () => onPick(n), radius: 100, selected: n == chosen, color: n == chosen ? context.c.accent : context.c.surface,
          border: n == chosen ? context.c.accent : context.c.border, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Text(n, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: n == chosen ? context.c.onAccent : context.c.text))),
      ]);
}

class _PassField extends StatefulWidget {
  final TextEditingController text;
  final VoidCallback? onDone;
  const _PassField(this.text, {this.onDone});
  @override
  State<_PassField> createState() => _PassFieldState();
}
class _PassFieldState extends State<_PassField> {
  bool hidden = true;
  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.text, obscureText: hidden, autocorrect: false, enableSuggestions: false, maxLength: 63,
        onSubmitted: (_) => widget.onDone?.call(),
        decoration: InputDecoration(counterText: '', suffixIcon: IconButton(
            tooltip: hidden ? 'Show password' : 'Hide password', icon: TsIcon('eye', size: 20, color: hidden ? context.c.dim : context.c.accentHi),
            onPressed: () => setState(() => hidden = !hidden))));
}

/// The web app's drawings, in the colours of the theme.
class _Drawing extends StatelessWidget {
  final String svg, label;
  const _Drawing(this.svg, this.label);
  static String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: SvgPicture.string(
        svg.replaceAll('{surface}', hex(c.surface)).replaceAll('{faint}', hex(c.faint)).replaceAll('{accent}', hex(c.accent))
            .replaceAll('{green}', hex(c.green)).replaceAll('{dim}', hex(c.dim)), semanticsLabel: label)));
  }
}
