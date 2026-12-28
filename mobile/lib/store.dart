import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart' hide Radio;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'art.dart';
import 'native.dart';
import 'radio.dart';

const kPhone = 'phone';                       // the choice "This tablet": the app plays itself
const kSourceLabels = {
  'LOCAL_INTERNET_RADIO': 'Internet radio', 'SPOTIFY': 'Spotify', 'BLUETOOTH': 'Bluetooth',
  'AUX': 'AUX', 'PRODUCT': 'TV / Optical', 'STANDBY': 'Standby', 'INVALID_SOURCE': 'Idle', 'AIRPLAY': 'AirPlay',
};
const _trackSources = {
  'SPOTIFY', 'BLUETOOTH', 'AIRPLAY', 'STORED_MUSIC', 'STORED_MUSIC_MEDIA_RENDERER',
  'UPNP', 'DEEZER', 'AMAZON', 'PANDORA', 'QPLAY',
};
const kDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];       // server: 0 = Monday

// ── Texts ──
String two(int n) => n.toString().padLeft(2, '0');

String daysText(List<int> days) {
  if (days.isEmpty) return 'Once';
  if (days.length == 7) return 'Every day';
  final k = days.join(',');
  if (k == '0,1,2,3,4') return 'Weekdays';
  if (k == '5,6') return 'Weekends';
  if (days.length == 6) return 'Every day but ${kDays[[0, 1, 2, 3, 4, 5, 6].firstWhere((d) => !days.contains(d))]}';
  return days.map((d) => kDays[d]).join(' ');
}

/// Epoch seconds as "today 07:00", "tomorrow 07:00", "Mon 07:00" or "3 Jan 07:00".
String whenText(num at, [DateTime? clock]) {
  final d = DateTime.fromMillisecondsSinceEpoch((at * 1000).round()), now = clock ?? DateTime.now();
  final hm = '${two(d.hour)}:${two(d.minute)}';
  final diff = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  if (diff == 0) return 'today $hm';
  if (diff == 1) return 'tomorrow $hm';
  if (diff == -1) return 'yesterday $hm';
  if (diff.abs() < 7) return '${kDays[d.weekday - 1]} $hm';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} $hm';
}

String fmtSleep(num sec) {
  final m = (sec / 60).ceil();
  return m >= 60 ? '${m ~/ 60}h${m % 60 > 0 ? two(m % 60) : ''}' : '${m}m';
}
String sleepWords(num sec) => fmtSleep(sec).replaceFirst(RegExp(r'm$'), ' min');

class Song {
  final String title, artist, cover, station, stationArt;
  const Song(this.title, this.artist, this.cover, this.station, this.stationArt);
  String get text => [title, artist].where((x) => x.isNotEmpty).join(' — ');
}

/// What the player shows.
class NowView {
  final String title, sub, badge, mini, art, cover;
  const NowView({this.title = '—', this.sub = '', this.badge = '—', this.mini = '', this.art = '', this.cover = ''});
}

/// Everything the screens show and do; the counterpart of the web app's script.
class Store extends ChangeNotifier with WidgetsBindingObserver {
  final Api api;
  late final Pictures pictures;
  late final Radio radio;
  final bool polls;
  Store(this.api, {this.polls = true}) {
    pictures = Pictures(api);
    api.onError = (m) => toast(m, error: true);
    api.onSignIn = () {
      if (signIn) return;
      signIn = true;
      notifyListeners();
    };
  }

  late SharedPreferences _prefs;
  bool started = false, signIn = false;
  String tz = 'UTC', version = '';
  bool tablet = false;
  String get phoneName => tablet ? 'This tablet' : 'This phone';
  ThemeMode theme = ThemeMode.system;

  // ── State ──
  List<Device> devices = [];
  String deviceId = '';
  bool get phoneMode => deviceId == kPhone;
  Device? get device => devices.where((d) => d.id == deviceId).firstOrNull;
  String get deviceName => phoneMode ? phoneName : device?.name ?? 'SoundTouch';

  Map? spk;
  Station? current;
  List<Preset> presets = [];
  List<Station> favorites = [], recent = [], results = [];
  bool searching = false;
  String query = '';
  NowView view = const NowView();
  Song? song;
  bool showPause = false, sounding = false, muted = false, offline = false, powerBusy = false;
  String offTitle = '', offText = '';
  int volume = 20;
  List<({String source, String label, String account})> sources = [];
  Map? alarmSummary;
  String get source => '${spk?['source'] ?? ''}';
  String get playStatus => '${spk?['playStatus'] ?? ''}';
  bool get standby => source == 'STANDBY';
  bool get hasSource => !offline && !['STANDBY', 'INVALID_SOURCE', ''].contains(source);
  bool get hasTracks => _trackSources.contains(source);

  // ── Messages ──
  ({String text, bool error, int no})? message;
  Timer? _toastTimer;
  int _toastNo = 0;
  void toast(String text, {bool error = false}) {
    message = (text: text, error: error, no: ++_toastNo);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 3200), () { message = null; notifyListeners(); });
    notifyListeners();
  }

  // ── Start ──
  Future<void> start(Radio r, SharedPreferences prefs, {required bool isTablet}) async {
    radio = r;
    _prefs = prefs;
    tablet = isTablet;
    radio.onChanged = () { if (phoneMode) refresh(); };
    radio.onWontPlay = (name) {
      toast("$name won't play on ${phoneName.toLowerCase()}", error: true);
      _stopTuning();
      current = null;
      refresh();
    };
    theme = ThemeMode.values.asNameMap()[prefs.getString('theme') ?? ''] ?? ThemeMode.system;
    tz = await Native.timeZone();
    WidgetsBinding.instance.addObserver(this);
    await load();
  }

  Future<void> load() async {
    await loadDevices();
    if (signIn) { started = true; notifyListeners(); return; }
    await refresh();
    started = true;
    notifyListeners();
    _poll(front: true);
    await Future.wait([loadFavorites(), loadRecent(), loadPresets()]);
    await refresh();
    unawaited(api.post('/api/clock/zone', {'tz': tz}, true));      // speakers' clocks follow it
    final v = await api.get('/api/version', quiet: true);
    if (v != null) { version = 'v${v['version']} · ${v['commit']}'; notifyListeners(); }
  }

  /// After the sign-in page: carry on where we were.
  Future<void> signedIn() async {
    await api.loadCookie();
    signIn = false;
    notifyListeners();
    await load();
  }

  void cycleTheme() {
    theme = {ThemeMode.system: ThemeMode.light, ThemeMode.light: ThemeMode.dark, ThemeMode.dark: ThemeMode.system}[theme]!;
    _prefs.setString('theme', theme.name);
    toast({ThemeMode.system: 'Theme: same as this device', ThemeMode.light: 'Theme: light', ThemeMode.dark: 'Theme: dark'}[theme]!);
  }

  // ── Polling: every 3 s in front; behind a locked screen only for the song that plays here ──
  Timer? _pollTimer;
  void _poll({required bool front}) {
    _pollTimer?.cancel();
    if (!polls) return;
    if (front) {
      _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => refresh());
    } else {
      _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (phoneMode && radio.station != null && radio.wantPlay) refresh();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) { refresh(); _poll(front: true); }
    if (state == AppLifecycleState.paused) _poll(front: false);
  }

  // ── Devices ──
  Future<void> loadDevices() async {
    final list = await api.get('/api/devices', quiet: true);
    if (list is List) devices = [for (final d in list) Device(d)];
    if (deviceId.isNotEmpty && (phoneMode || device != null)) { notifyListeners(); return; }
    final saved = _prefs.getString('device') ?? '';
    deviceId = saved == kPhone ? kPhone
        : (devices.where((d) => d.id == saved).firstOrNull ?? devices.where((d) => d.primary).firstOrNull ?? devices.firstOrNull)?.id ?? '';
    api.device = phoneMode ? '' : deviceId;
    notifyListeners();
  }

  int _gen = 0;                 // answers for the previous speaker are dropped
  Future<void> selectDevice(String id, {bool quiet = false}) async {
    if (id == deviceId) return;
    if (phoneMode) await radio.stop();       // leaving this device: it stops playing
    _gen++;
    deviceId = id;
    api.device = phoneMode ? '' : id;
    await _prefs.setString('device', id);
    spk = null; current = null; presets = []; song = null; sources = []; alarmSummary = null;
    view = const NowView(); showPause = sounding = offline = muted = false;
    _fails = 0; _everOnline = false; _sourcesFor = ''; _sleep = null;
    cancelAssign(); _stopTuning(); editPresets(false);
    notifyListeners();
    await refresh();
    await loadPresets();
    if (quiet) return;
    if (phoneMode) { toast('Plays on ${phoneName.toLowerCase()} now'); }
    else if (device != null) { toast('Now controlling ${device!.name}'); }
  }

  /// A speaker was removed: move on to the first one left.
  Future<void> deviceRemoved(String id) async {
    if (id != deviceId) return loadDevices();
    await _prefs.remove('device');
    deviceId = '';
    await loadDevices();
    final next = deviceId;
    deviceId = '';
    await selectDevice(next, quiet: true);
  }

  // ── Status ──
  Map? _song;                   // what plays here, from the server
  String _songFor = '';
  DateTime _songAt = DateTime(0);
  Future<Map?> _phoneStatus() async {
    final st = radio.station;
    if (st != null && st.url != _songFor) { _song = null; _songFor = st.url; _songAt = DateTime(0); }
    // Paused: keep the last song, so the lock screen doesn't change.
    if (st != null && radio.wantPlay && !radio.reconnecting &&
        DateTime.now().difference(_songAt).inMilliseconds > 2500) {
      _songAt = DateTime.now();
      final r = await api.get('/api/song?url=${Uri.encodeQueryComponent(st.url)}&name=${Uri.encodeQueryComponent(st.name)}',
          quiet: true, timeout: const Duration(seconds: 10));
      if (r is Map && radio.station == st) _song = r['song'] as Map?;
    }
    final now = radio.station;
    if (now != null) unawaited(radio.nowPlaying(now.url == _songFor ? _song : null));
    int vol;
    try { vol = await Native.volume(); } catch (_) { vol = volume; }
    return {
      'source': now != null ? 'LOCAL_INTERNET_RADIO' : 'INVALID_SOURCE', 'note': radio.note,
      'playStatus': now == null ? '' : radio.buffering ? 'BUFFERING_STATE' : radio.paused ? 'PAUSE_STATE' : 'PLAY_STATE',
      'track': '', 'artist': '', 'album': '', 'stationName': now?.name ?? '', 'art': now?.favicon ?? '',
      'volume': '$vol', 'muted': '${radio.muted}',
      'song': radio.note.isEmpty && now?.url == _songFor ? _song : null, 'sleep': null, 'alarm': null,
    };
  }

  int _fails = 0;
  bool _everOnline = false, _refreshing = false, _again = false;

  Future<void> refresh() async {
    if (deviceId.isEmpty && devices.isEmpty) await loadDevices();
    if (_refreshing) { _again = true; return; }
    _refreshing = true;
    try {
      do {
        _again = false;
        await _refreshOnce();
      } while (_again);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _refreshOnce() async {
    final gen = _gen;
    final s = phoneMode ? await _phoneStatus()
        : await api.get('/api/status', quiet: true, timeout: const Duration(seconds: 20));
    if (gen != _gen) { _again = true; return; }
    if (s is! Map) {
      // Unreachable only after two failed polls in a row, or at once if it never answered.
      if (++_fails >= 2 || !_everOnline) _setOffline();
      return;
    }
    _fails = 0;
    _everOnline = true;
    offline = false;
    if (_sourcesFor != deviceId && !phoneMode) unawaited(_loadSources());
    final before = spk?['stationName'];
    spk = s;
    apply(s);
    notifyListeners();
    if (before != s['stationName']) unawaited(loadPresets());
  }

  /// Turns a status answer into what the player shows.
  void apply(Map s) {
    String t(String k) => '${s[k] ?? ''}';
    final src = t('source'), status = t('playStatus'), station = t('stationName'), track = t('track');
    current = _resolveCurrent(src, station.isNotEmpty ? station : track);
    if (_tuningDone(src, status, station, track)) {
      final sg = src == 'LOCAL_INTERNET_RADIO' ? s['song'] as Map? : null;
      final art = t('art').isNotEmpty ? t('art') : current?.favicon ?? '';
      final name = station.isNotEmpty ? station : current?.name ?? '';
      final note = t('note'), label = kSourceLabels[src] ?? src;
      if (sg != null) {
        final artist = '${sg['artist'] ?? ''}', cover = '${sg['cover'] ?? ''}';
        song = Song('${sg['title'] ?? ''}', artist, cover, name, art);
        view = NowView(title: song!.title, sub: note.isNotEmpty ? note : artist.isNotEmpty ? artist : name,
            badge: name.isNotEmpty ? name : label, art: art, cover: cover,
            mini: artist.isNotEmpty ? '$artist · $name' : name);
      } else {
        song = null;
        var title = [track, station, label, '—'].firstWhere((x) => x.isNotEmpty);
        var badge = label.isEmpty ? '—' : label;
        var sub = src == 'LOCAL_INTERNET_RADIO'
            ? (track.isNotEmpty && station.isNotEmpty && track != station ? station : current?.meta ?? '')
            : [t('artist'), t('album')].where((x) => x.isNotEmpty).join(' · ');
        if (phoneMode && src == 'INVALID_SOURCE') {
          title = 'Pick a station'; sub = 'It plays here, on ${phoneName.toLowerCase()}'; badge = phoneName;
        }
        if (src == 'STANDBY') { title = 'Tap play to turn it on'; sub = 'or the power button in the corner'; }
        view = NowView(title: title, sub: note.isNotEmpty ? note : sub, badge: badge, art: art,
            mini: note.isNotEmpty ? note : label);
      }
      showPause = status == 'PLAY_STATE' || status == 'BUFFERING_STATE';
      sounding = status == 'PLAY_STATE';
    }
    if (DateTime.now().isAfter(_volBusy)) volume = int.tryParse(t('volume')) ?? 0;
    muted = t('muted') == 'true';
    _setSleep(s['sleep'] as Map?);
    _setAlarm(s['alarm'] as Map?);
  }

  Station? _resolveCurrent(String src, String name) {
    if (src != 'LOCAL_INTERNET_RADIO') return null;
    if (phoneMode) return radio.station;
    if (current != null && current!.name == name) return current;
    return [...recent, ...favorites, ...presets.where((p) => p.url.isNotEmpty).map((p) => p.station)]
        .where((s) => s.name == name).firstOrNull;
  }

  void _setOffline() {
    offline = true;
    _stopTuning();
    showPause = sounding = false;
    if (api.lastFail == 'server') {
      offTitle = 'Server unreachable';
      offText = "This app can't reach the TouchingSounds server. Check this device's internet connection.";
    } else {
      offTitle = '${device?.name ?? 'The speaker'} is unreachable';
      offText = 'It may be switched off or off Wi-Fi, or the network link to it may be down. '
          'The app keeps trying every few seconds.';
    }
    notifyListeners();
  }

  bool retrying = false;
  Future<void> retryNow() async {
    retrying = true;
    _fails = 1;
    notifyListeners();
    await refresh();
    retrying = false;
    if (offline) { toast('Still unreachable', error: true); } else { notifyListeners(); }
  }

  // ── Controls ──
  Future<void> key(String name) async {
    if (phoneMode) return _phoneKey(name);
    await api.post('/api/key/$name');
    Timer(const Duration(milliseconds: 500), refresh);
  }

  Future<void> _phoneKey(String name) async {
    switch (name) {
      case 'PLAY': await radio.play();
      case 'PAUSE': await radio.pause();
      case 'STOP': await radio.stop(); current = null;
      case 'MUTE': await radio.toggleMute();
    }
    await refresh();
  }

  Future<void> togglePower() async {
    powerBusy = true;
    notifyListeners();
    final r = await api.post('/api/power', {'on': standby});
    powerBusy = false;
    if (r is Map) toast(r['on'] == true ? 'Speaker on' : 'Speaker in standby');
    await refresh();
  }

  Future<void> togglePlay() async {
    if (standby) return togglePower();
    final playing = showPause;
    showPause = !playing;                     // show it now; the next refresh confirms it
    notifyListeners();
    await key(playing ? 'PAUSE' : 'PLAY');
  }

  DateTime _volBusy = DateTime(0);
  Timer? _volTimer;
  void setVolume(int v) {
    volume = v;
    _volBusy = DateTime.now().add(const Duration(milliseconds: 1500));
    notifyListeners();
    if (phoneMode) { Native.setVolume(v); return; }
    _volTimer?.cancel();
    _volTimer = Timer(const Duration(milliseconds: 200), () => api.post('/api/volume', {'level': v}));
  }

  String _sourcesFor = '';
  Future<void> _loadSources() async {
    final d = deviceId;
    final list = await api.get('/api/sources', quiet: true);
    if (list is! List || d != deviceId) return;
    _sourcesFor = d;
    sources = [
      for (final (src, label, acct) in [('AUX', 'AUX', 'AUX'), ('BLUETOOTH', 'Bluetooth', ''), ('PRODUCT', 'TV / Optical', 'TV')])
        for (final x in list.where((x) => x['source'] == src).take(1))
          (source: src, label: label, account: '${x['account'] ?? ''}'.isEmpty ? acct : '${x['account']}'),
    ];
    notifyListeners();
  }

  Future<void> selectSource(String src, String account) async {
    await api.post('/api/source', {'source': src, 'account': account});
    Timer(const Duration(milliseconds: 600), refresh);
  }

  // ── Stations ──
  Future<void> playStation(Station st) async {
    startTuning(st);
    if (phoneMode) {
      final saved = api.post('/api/history', st.toJson(), true);
      current = st;
      unawaited(saved.then((_) => loadRecent()));
      await radio.start(st, saved: saved);
      return;
    }
    final ok = await api.post('/api/play', st.toJson());
    if (ok == null) { _stopTuning(); await refresh(); return; }
    current = st;
    await loadRecent();
    Timer(const Duration(milliseconds: 900), refresh);
  }

  // Shows the chosen station at once, until the speaker plays it or 15 s pass.
  ({String name, DateTime until})? _tuning;
  bool get tuning => _tuning != null;
  void startTuning(Station st) {
    _tuning = (name: st.name, until: DateTime.now().add(const Duration(seconds: 15)));
    song = null;
    view = NowView(title: st.name, sub: 'Tuning in…', badge: 'Internet radio', mini: 'Tuning in…', art: st.favicon);
    showPause = true;
    sounding = false;
    notifyListeners();
  }
  void _stopTuning() => _tuning = null;
  bool _tuningDone(String src, String status, String station, String track) {
    final t = _tuning;
    if (t == null) return true;
    final arrived = src == 'LOCAL_INTERNET_RADIO' && status == 'PLAY_STATE' && (station == t.name || track == t.name);
    if (!arrived && DateTime.now().isBefore(t.until) && !(phoneMode && radio.note.isNotEmpty)) return false;
    _stopTuning();
    return true;
  }

  bool isCurrent(Station st) => source == 'LOCAL_INTERNET_RADIO' && current?.url == st.url;
  bool isFavorite(Station st) => favorites.any((f) => f.url == st.url || (st.id.isNotEmpty && f.id == st.id));

  Future<void> toggleFavorite(Station st) async {
    final have = favorites.where((f) => f.url == st.url || (st.id.isNotEmpty && f.id == st.id)).firstOrNull;
    if (have != null) {
      if (await api.delete('/api/favorites/${Uri.encodeComponent(have.id)}') != null) toast('Removed from favorites');
    } else if (await api.post('/api/favorites', st.toJson()) != null) {
      toast('Added to favorites');
    }
    await loadFavorites();
  }

  Future<void> loadFavorites() async {
    final r = await api.get('/api/favorites', quiet: true);
    if (r is List) { favorites = [for (final m in r) Station.from(m)]; notifyListeners(); }
  }
  Future<void> loadRecent() async {
    final r = await api.get('/api/history', quiet: true);
    if (r is List) { recent = [for (final m in r) Station.from(m)]; notifyListeners(); }
  }
  Future<void> clearRecent() async { await api.delete('/api/history'); await loadRecent(); }

  int _searchNo = 0;
  Future<void> search(String text) async {
    query = text.trim();
    final no = ++_searchNo;
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(query)) {
      results = [Station(name: 'Custom stream', url: query)];
      searching = false;
    } else if (query.length < 2) {
      results = [];
      searching = false;
    } else {
      searching = true;
      notifyListeners();
      final r = await api.get('/api/search?q=${Uri.encodeQueryComponent(query)}');
      if (no != _searchNo) return;                 // a newer search is under way
      results = r is List ? [for (final m in r) Station.from(m)] : [];
      searching = false;
    }
    notifyListeners();
  }

  // ── Presets ──
  Future<void> loadPresets() async {
    final d = deviceId;
    final r = await api.get('/api/presets', quiet: true);
    if (r is List && d == deviceId) { presets = [for (final m in r) Preset(m)]; notifyListeners(); }
  }
  Preset? preset(int slot) => presets.where((p) => p.id == slot && p.source.isNotEmpty).firstOrNull;
  bool presetPlays(Preset p) => source == 'LOCAL_INTERNET_RADIO' &&
      (current != null && p.url.isNotEmpty ? p.url == current!.url : spk?['stationName'] == p.name);

  Future<void> playPreset(Preset p) async {
    if (phoneMode) {
      if (p.url.isNotEmpty) return playStation(p.station);
      return toast("Preset ${p.id} isn't a radio station", error: true);
    }
    if (p.name.isNotEmpty) startTuning(p.station);
    await key('PRESET_${p.id}');
  }

  Future<bool> savePreset(int slot, Station st) async {
    final ok = await api.put('/api/presets/$slot', st.brief) != null;
    if (ok) toast('Saved to preset $slot');
    await loadPresets();
    return ok;
  }

  bool presetEdit = false;
  int armedSlot = 0, assignSlot = 0;
  Timer? _armTimer;
  void editPresets(bool on) { presetEdit = on; armPreset(0); }
  void armPreset(int slot) {
    _armTimer?.cancel();
    armedSlot = slot;
    if (slot > 0) _armTimer = Timer(const Duration(seconds: 5), () => armPreset(0));
    notifyListeners();
  }
  Future<void> clearPreset(Preset p) async {
    armPreset(0);
    if (await api.delete('/api/presets/${p.id}') != null) toast('Preset ${p.id} cleared: ${p.name}');
    await loadPresets();
    if (presets.every((x) => x.source.isEmpty)) editPresets(false);
  }
  void startAssign(int slot) { assignSlot = slot; notifyListeners(); }
  void cancelAssign() { if (assignSlot != 0) { assignSlot = 0; notifyListeners(); } }
  Future<void> assign(Station st) async {
    final slot = assignSlot;
    cancelAssign();
    await savePreset(slot, st);
  }

  // ── Sleep timer ──
  Map? _sleep;
  DateTime _sleepAt = DateTime.now();
  void _setSleep(Map? s) { _sleep = s; _sleepAt = DateTime.now(); }
  double get sleepLeft => _sleep == null ? 0
      : max(0, (_sleep!['remaining'] as num) - DateTime.now().difference(_sleepAt).inMilliseconds / 1000);
  int get sleepMinutes => sleepLeft > 0 ? (_sleep!['minutes'] as num?)?.toInt() ?? 0 : 0;
  Future<void> setSleep(int minutes) async {
    final r = await api.post('/api/sleep', {'minutes': minutes});
    if (r is! Map) return;
    _setSleep(r['sleep'] as Map?);
    toast(minutes > 0 ? 'Standby in ${sleepWords(minutes * 60)}' : 'Sleep timer off');
  }

  // ── Alarms ──
  void _setAlarm(Map? sum) {
    alarmSummary = sum;
    final bad = sum?['problem'] as Map?;
    if (bad == null) return;
    final k = '$deviceId|${bad['at']}';
    if (_prefs.getString('alarm-problem') == k) return;
    _prefs.setString('alarm-problem', k);
    toast("The ${whenText(bad['at'])} alarm didn't play: ${bad['msg']}", error: true);
  }

  /// For tests: a store without a device around it.
  void testPrefs(SharedPreferences p) => _prefs = p;
}
