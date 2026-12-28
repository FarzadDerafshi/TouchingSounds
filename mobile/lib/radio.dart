import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'art.dart';
import 'native.dart';

/// "This tablet": the app plays the radio itself. Android's media session carries the
/// title, picture and buttons to the lock screen, the notification and the car.
class Radio extends BaseAudioHandler {
  final Api api;
  final Pictures pictures;
  Radio(this.api, this.pictures) {
    // A failure is told by _connect while connecting, by this stream afterwards.
    _player.errorStream.listen((_) { if (!_connecting) _failed(); });
    _player.processingStateStream.listen((s) {
      // A radio station never ends by itself: the connection was closed.
      if (s == ProcessingState.completed && station != null && wantPlay && !_connecting) return _lost();
      if (s == ProcessingState.ready && _player.playing) _sounding();
      _changed();
    });
    _player.playingStream.listen((playing) {
      if (playing) {
        if (_player.processingState == ProcessingState.ready) _sounding();
      } else if (!_connecting && !reconnecting && wantPlay) {
        // Paused by Android itself: a call, or headphones unplugged.
        wantPlay = false;
        _pausedAt = DateTime.now();
      } 
      if (playing && !wantPlay && station != null) wantPlay = true;     // resumed after a call
      _changed();
    });
    Timer.periodic(const Duration(seconds: 2), (_) => _watch());
  }

  // Its header proxy breaks HLS stations; Android sends the headers itself.
  final _player = AudioPlayer(userAgent: 'TouchingSounds', useProxyForRequestHeaders: false);
  static const _retryMax = Duration(minutes: 2), _tryMax = Duration(seconds: 15),
      _stallMax = Duration(seconds: 10), _resumeMax = Duration(minutes: 1);

  Station? station;
  bool wantPlay = false;          // nobody paused or stopped it
  String note = '';               // shown under the station while reconnecting, or after giving up
  bool muted = false;
  void Function()? onChanged;
  void Function(String msg)? onWontPlay;

  bool _hasPlayed = false;        // this station has sounded here: a failure is a lost connection
  bool _connecting = false, _viaServer = false;
  Future<dynamic>? _saved;        // the server only passes on stations it knows
  DateTime? _pausedAt, _retrySince;
  Timer? _retryTimer, _unload;
  int _tries = 0, _turn = 0;

  bool get reconnecting => _retrySince != null;
  bool get paused => !wantPlay;
  bool get buffering => wantPlay && (reconnecting || _connecting || _player.processingState != ProcessingState.ready);

  Future<void> start(Station st, {Future<dynamic>? saved}) async {
    if (st.url != station?.url) { _hasPlayed = false; _viaServer = false; }
    station = st;
    _saved = saved;
    note = '';
    _retryEnd();
    unawaited(nowPlaying(null));
    await _connect();
  }

  /// Live radio: always connects afresh, never resumes an old buffer.
  Future<void> _connect() async {
    final st = station;
    if (st == null) return;
    final turn = ++_turn;
    wantPlay = true;
    _connecting = true;
    _movedAt = DateTime.now();
    _unload?.cancel();
    _changed();
    unawaited(Native.keepWifi(true));
    try {
      final Uri uri;
      if (_viaServer) {
        await _saved;
        uri = Api.uri('/api/listen?url=${Uri.encodeQueryComponent(st.url)}');
      } else {
        uri = Uri.parse(st.url);
      }
      if (turn != _turn) return;
      await _player.setAudioSource(AudioSource.uri(uri, headers: _viaServer ? api.headers : null))
          .timeout(_tryMax);
      if (turn != _turn) return;
      _connecting = false;
      if (!wantPlay) return;                        // paused meanwhile
      unawaited(_player.play());
      if (_player.processingState == ProcessingState.ready) _sounding();
      _changed();
    } on PlayerInterruptedException {
      // Another station took over.
    } catch (_) {
      if (turn != _turn) return;
      _connecting = false;
      _failed();
    }
  }

  void _failed() {
    if (station == null || _connecting) return;
    if (!wantPlay) return;                          // lost while paused: play connects again
    if (_hasPlayed || reconnecting) return _lost();
    if (!_viaServer) {                              // Android can't play it: the server can turn it into MP3
      _viaServer = true;
      unawaited(_connect());
      return;
    }
    final name = station!.name;
    unawaited(stop());
    onWontPlay?.call(name);
  }

  void _sounding() {
    if (_connecting) return;
    _hasPlayed = true;
    _movedAt = DateTime.now();
    if (reconnecting || note.isNotEmpty) { _retryEnd(); note = ''; }
  }

  // ── Reconnecting ──
  void _lost() {
    if (_retryTimer?.isActive ?? false) return;     // the next try is already planned
    final now = DateTime.now();
    if (_retrySince == null) {
      _retrySince = now;
      _tries = 0;
      note = 'Reconnecting…';
    } else if (now.difference(_retrySince!) > _retryMax) {
      return _giveUp();
    }
    _turn++;
    _connecting = false;
    _retryTimer = Timer(Duration(milliseconds: min(1000 * pow(2, _tries).toInt(), 5000)), _tryAgain);
    _tries++;
    _changed();
  }

  void _tryAgain() {
    _retryTimer?.cancel();
    if (reconnecting) unawaited(_connect());
  }

  void _retryEnd() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retrySince = null;
    _tries = 0;
  }

  // The station stays, paused, so play is all it takes.
  void _giveUp() {
    _retryEnd();
    _turn++;
    wantPlay = false;
    _pausedAt = null;
    note = 'Connection lost. Tap play to try again';
    unawaited(_player.stop());
    unawaited(Native.keepWifi(false));
    _changed();
  }

  // A connection can also go quiet without any error: watch that the sound moves on.
  Duration _lastPos = Duration.zero;
  DateTime _movedAt = DateTime.now();
  void _watch() {
    final pos = _player.position;
    if (station == null || !wantPlay || _connecting || _player.position != _lastPos) {
      _lastPos = pos;
      _movedAt = DateTime.now();
      // Sound again after a reconnect: position is the proof.
    } else if (DateTime.now().difference(_movedAt) > _stallMax && !(_retryTimer?.isActive ?? false)) {
      _hasPlayed ? _lost() : _failed();
    }
  }

  // ── Buttons: the app's, the lock screen's, the headphones' and the car's ──
  @override
  Future<void> play() async {
    final st = station;
    if (st == null) return;
    if (reconnecting) return _tryAgain();
    final p = _pausedAt;
    if (note.isEmpty && p != null && DateTime.now().difference(p) < _resumeMax &&
        _player.processingState == ProcessingState.ready) {
      wantPlay = true;
      _unload?.cancel();
      unawaited(Native.keepWifi(true));
      unawaited(_player.play());
      _changed();
      return;
    }
    note = '';
    await _connect();
  }

  @override
  Future<void> pause() async {
    wantPlay = false;
    _pausedAt = DateTime.now();
    if (reconnecting || _connecting) {
      _retryEnd();
      _turn++;
      _connecting = false;
      note = '';
      _pausedAt = null;
      unawaited(_player.stop());
    } else {
      unawaited(_player.pause());
      // After a minute play reconnects anyway: don't keep downloading until then.
      _unload = Timer(_resumeMax, () { if (!wantPlay) _player.stop(); });
    }
    unawaited(Native.keepWifi(false));
    _changed();
  }

  @override
  Future<void> stop() async {
    _turn++;
    _retryEnd();
    _unload?.cancel();
    wantPlay = _connecting = false;
    note = '';
    station = null;
    _nowKey = '';
    unawaited(Native.keepWifi(false));
    await _player.stop();
    mediaItem.add(null);
    _changed();
    await super.stop();
  }

  Future<void> toggleMute() async {
    muted = !muted;
    await _player.setVolume(muted ? 0 : 1);
    _changed();
  }

  static const _stopButton = MediaControl(androidIcon: 'drawable/ic_stop', label: 'Stop', action: MediaAction.stop);

  void _changed() {
    final st = station;
    playbackState.add(PlaybackState(
      controls: st == null ? [] : [wantPlay ? MediaControl.pause : MediaControl.play, _stopButton],
      androidCompactActionIndices: st == null ? null : const [0, 1],
      processingState: st == null ? AudioProcessingState.idle
          : buffering ? AudioProcessingState.buffering : AudioProcessingState.ready,
      playing: st != null && wantPlay,
    ));
    onChanged?.call();
  }

  // ── What the lock screen and the car show ──
  String _nowKey = '';
  int _nowTurn = 0;
  Uri? _icon;
  Future<Uri> _ownIcon() async {
    if (_icon != null) return _icon!;
    final f = File('${(await getTemporaryDirectory()).path}/ts_icon.png');
    final data = await rootBundle.load('assets/icon.png');
    await f.writeAsBytes(data.buffer.asUint8List());
    return _icon = f.uri;
  }

  /// Title and picture in one go: the picture is fetched first, for at most 3 seconds.
  Future<void> nowPlaying(Map? song) async {
    final st = station;
    if (st == null) return;
    final cover = '${song?['cover'] ?? ''}';
    final key = '${st.url}\n${song?['artist']}\n${song?['title']}\n$cover\n$note';
    if (key == _nowKey) return;
    _nowKey = key;
    final turn = ++_nowTurn;
    final artist = '${song?['artist'] ?? ''}';
    MediaItem item(Uri? art) => MediaItem(
          id: st.url, title: song != null ? '${song['title']}' : st.name,
          artist: note.isNotEmpty ? note : song == null ? 'TouchingSounds' : artist.isEmpty ? st.name : artist,
          album: song != null ? st.name : '', isLive: true,
          // As a bitmap only: an artUri would also hand out the file's address, which
          // the lock screen may not open, and then it keeps the picture it had.
          extras: {'artCacheFile': art?.toFilePath()});
    void show(Uri art) {
      if (turn == _nowTurn && station == st) mediaItem.add(item(art));
    }
    Future<Uri> art() async {
      for (final url in [cover, st.favicon]) {
        final p = await pictures.load(url);
        if (p != null && !p.svg && p.file != null && await p.file!.exists()) return p.file!.uri;
      }
      return _ownIcon();
    }
    final wanted = art();
    try {
      show(await wanted.timeout(const Duration(seconds: 3)));
    } on TimeoutException {
      show(await _ownIcon());
      show(await wanted);
    }
  }
}
