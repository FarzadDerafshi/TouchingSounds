import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart' hide Radio;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'library.dart';
import 'login.dart';
import 'player.dart';
import 'radio.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wizard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final store = Store(Api());
  runApp(TouchingSounds(store));
  final radio = await AudioService.init(
    builder: () => Radio(store.api, store.pictures),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'app.touchingsounds.radio',
      androidNotificationChannelName: 'Radio on this device',
      androidNotificationIcon: 'drawable/ic_notification',
      androidStopForegroundOnPause: true,
      artDownscaleWidth: 800, artDownscaleHeight: 800,
    ),
  );
  await store.api.loadCookie();
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  await store.start(radio, await SharedPreferences.getInstance(),
      isTablet: view.physicalSize.shortestSide / view.devicePixelRatio >= 600);
}

class TouchingSounds extends StatelessWidget {
  final Store store;
  const TouchingSounds(this.store, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => MaterialApp(
        title: 'TouchingSounds', debugShowCheckedModeBanner: false,
        theme: buildTheme(Tc.day), darkTheme: buildTheme(Tc.night), themeMode: store.theme,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: barsFor(context.c), child: StoreScope(store: store, child: Toasts(store: store, child: child!))),
        home: !store.started ? const _Starting() : store.signIn ? SignInView(store: store) : const Home(),
      ));
}

class _Starting extends StatelessWidget {
  const _Starting();
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/icon.png', width: 96, height: 96)),
        const SizedBox(height: 26), const Spinner(size: 26),
      ])));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;                          // 0 player, 1 search, 2 favorites, 3 recent
  int lib = 1;                          // the library next to the player on a wide screen

  void _assign(int slot) {
    context.store.startAssign(slot);
    setState(() { lib = 1; tab = 1; });
  }
  void _show(int t) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (t == 0) context.store.cancelAssign();
    setState(() { tab = t; if (t > 0) lib = t; });
  }

  Widget _library(int which, {double bottom = 16, VoidCallback? done}) => switch (which) {
        1 => SearchView(key: const ValueKey('search'), onAssigned: done, bottom: bottom),
        2 => FavoritesView(onAssigned: done, bottom: bottom),
        _ => RecentView(onAssigned: done, bottom: bottom),
      };

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      return PopScope(
        canPop: wide ? s.assignSlot == 0 : tab == 0,
        onPopInvokedWithResult: (did, _) { if (!did) wide ? s.cancelAssign() : _show(0); },
        child: Scaffold(
          body: DecoratedBox(
            decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0, -1.1), radius: 1.1, colors: [c.bgGrad, c.bg])),
            child: SafeArea(bottom: false, child: Center(child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1320 : 680),
              child: Padding(padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 16), child: Column(children: [
                const TopBar(),
                Expanded(child: wide ? _wide(context) : _narrow(context)),
              ])),
            ))),
          ),
          bottomNavigationBar: wide ? null : _bottom(context),
        ),
      );
    });
  }

  Widget _wide(BuildContext context) {
    final s = context.store, c = context.c;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 410, child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [PlayerView(onAssign: _assign), const Footer()])),
      const SizedBox(width: 24),
      Expanded(child: Column(children: [
        const AssignBanner(),
        Container(
          padding: const EdgeInsets.all(4), margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.border)),
          child: Row(children: [
            for (final (i, icon, name) in [(1, 'search', 'Search'), (2, 'heart', 'Favorites'), (3, 'clock', 'Recent')]) Expanded(child: Tap(
              onTap: () => setState(() { lib = i; tab = tab == 0 ? 0 : i; }), radius: 9, height: 46, selected: lib == i, color: lib == i ? c.surface2 : null,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TsIcon(icon, size: 17, color: lib == i ? c.accentHi : c.dim), const SizedBox(width: 8),
                Text(name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: lib == i ? c.accentHi : c.dim)),
                if (i == 2 && s.favorites.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 8),
                    child: Text('${s.favorites.length}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentHi))),
              ]),
            )),
          ]),
        ),
        Expanded(child: _library(lib, bottom: 24)),
      ])),
    ]);
  }

  Widget _narrow(BuildContext context) => tab == 0
      ? ListView(padding: const EdgeInsets.only(bottom: 16), children: [PlayerView(onAssign: _assign), const Footer()])
      : Column(children: [const AssignBanner(), Expanded(child: _library(tab, done: () => _show(0)))]);

  Widget? _bottom(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return null;       // the keyboard is up
    final c = context.c;
    return ColoredBox(color: c.bg, child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (tab != 0 && context.store.hasSource) Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: MiniPlayer(onOpen: () => _show(0)))),
      NavigationBar(
        height: 66, backgroundColor: c.surface, indicatorColor: c.accentSoft, selectedIndex: tab, onDestinationSelected: _show,
        destinations: [
          for (final (i, icon, name) in [(0, 'speaker', 'Player'), (1, 'search', 'Search'), (2, 'heart', 'Favorites'), (3, 'clock', 'Recent')])
            NavigationDestination(icon: TsIcon(icon, size: 22, color: tab == i ? c.accentHi : c.dim), label: name),
        ],
      ),
    ]));
  }
}

class Footer extends StatelessWidget {
  const Footer({super.key});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(8, 18, 8, 8), child: Text(
      'TouchingSounds for Android $kAppVersion${context.store.version.isEmpty ? '' : '\nServer ${context.store.version}'}',
      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.5, color: context.c.faint)));
}

class TopBar extends StatelessWidget {
  const TopBar({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [
      ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.asset('assets/icon.png', width: 30, height: 30, cacheWidth: 120)),
      const SizedBox(width: 9),
      if (MediaQuery.sizeOf(context).width >= MediaQuery.textScalerOf(context).scale(390)) Text.rich(TextSpan(style: const TextStyle(fontSize: 16), children: [
        const TextSpan(text: 'Touching', style: TextStyle(fontWeight: FontWeight.w300)),
        TextSpan(text: 'Sounds', style: TextStyle(fontWeight: FontWeight.w700, color: c.accent)),
      ])),
      const SizedBox(width: 12),
      Expanded(child: Align(alignment: Alignment.centerRight, child: _picker(context, s, c))),
      const SizedBox(width: 10),
      RoundBtn({ThemeMode.system: 'auto', ThemeMode.light: 'sun', ThemeMode.dark: 'moon'}[s.theme]!,
          label: 'Theme', size: 44, iconSize: 18, color: c.surface, onTap: s.cycleTheme),
    ]));
  }

  Widget _dot(Tc c, bool on) => Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? c.green : c.red));

  Widget _picker(BuildContext context, Store s, Tc c) => PopupMenuButton<String>(
        tooltip: 'Choose speaker', color: c.surface, elevation: 10, position: PopupMenuPosition.under, constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.border)),
        onOpened: s.loadDevices,
        onSelected: (id) => id == '+' ? openWizard(context, s, find: s.devices.length < 2) : s.selectDevice(id),
        itemBuilder: (_) => [
          for (final d in s.devices) _item(c, d.id, d.name, '${d.type.isEmpty ? d.id : d.type}${d.online ? '' : ' · offline'}', _dot(c, d.online), d.id == s.deviceId),
          _item(c, kPhone, s.phoneName, 'Plays here, not on a speaker', TsIcon('phone', size: 18, color: c.dim), s.phoneMode),
          const PopupMenuDivider(),
          PopupMenuItem(value: '+', height: 52, child: Row(children: [
            SizedBox(width: 22, child: TsIcon('plus', size: 18, color: c.accentHi)), const SizedBox(width: 10),
            Text('Add or manage speakers', style: TextStyle(fontWeight: FontWeight.w600, color: c.accentHi)),
          ])),
        ],
        child: Container(
          height: 44, padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(100), border: Border.all(color: c.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _dot(c, !s.offline), const SizedBox(width: 9),
            Flexible(child: Text(s.deviceName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.dim))),
            const SizedBox(width: 7), TsIcon('down', size: 15, color: c.dim),
          ]),
        ),
      );

  PopupMenuItem<String> _item(Tc c, String id, String name, String sub, Widget mark, bool on) => PopupMenuItem(value: id, height: 58, child: Row(children: [
        SizedBox(width: 22, child: Center(child: mark)), const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text)),
          Text(sub, style: TextStyle(fontSize: 12.5, color: c.faint)),
        ])),
        if (on) TsIcon('check', size: 18, color: c.accentHi),
      ]));
}
