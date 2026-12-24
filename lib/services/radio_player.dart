import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_player.dart';
import 'radio_service.dart';

/// Persisted radio playback controller owned by [AppState] so audio keeps
/// playing smoothly across tab switches and restarts.
class RadioController extends ChangeNotifier {
  RadioController(this._prefs)
    : _favorites = (_prefs.getStringList(_kFavorites) ?? const []).toSet(),
      _recentIds = List<String>.from(_prefs.getStringList(_kRecent) ?? const []);

  static const _kFavorites = 'ayoma.radio.favorites';
  static const _kRecent = 'ayoma.radio.recent';

  final SharedPreferences _prefs;

  NativePlayer? _player;
  StreamSubscription<PlayerEvent>? _events;
  Timer? _sleepTimer;

  RadioStation? _current;
  List<RadioStation> _queue = const [];
  bool _playing = false;
  bool _buffering = false;
  bool _muted = false;
  double _volume = 1.0;
  String? _error;
  String? _nowPlaying;
  DateTime? _sleepEndsAt;
  final Set<String> _favorites;
  final List<String> _recentIds;

  RadioStation? get current => _current;
  List<RadioStation> get queue => _queue;
  bool get hasStation => _current != null;
  bool get playing => _playing;
  bool get buffering => _buffering;
  bool get muted => _muted;
  double get volume => _volume;
  String? get error => _error;
  String? get nowPlaying => _nowPlaying;
  DateTime? get sleepEndsAt => _sleepEndsAt;
  Set<String> get favorites => _favorites;
  List<String> get recentIds => _recentIds;

  bool isActive(RadioStation station) => _current?.id == station.id;
  bool isFavorite(String stationId) => _favorites.contains(stationId);

  Duration? get sleepRemaining {
    final end = _sleepEndsAt;
    if (end == null) return null;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> play(RadioStation station, {List<RadioStation>? queue}) async {
    if (queue != null && queue.isNotEmpty) {
      _queue = queue;
    }
    if (_current?.id == station.id && _player != null && _error == null) {
      if (_playing) {
        await pause();
      } else {
        await resume();
      }
      return;
    }

    _recordRecent(station.id);
    _current = station;
    _error = null;
    _nowPlaying = null;
    _buffering = true;
    _playing = true;
    notifyListeners();

    await _disposePlayer();

    if (!NativePlayer.supported) {
      // Non-Android platforms (tests / web preview): reflect active state cleanly.
      _buffering = false;
      _playing = true;
      notifyListeners();
      return;
    }

    try {
      final isHls = station.streamUrl.toLowerCase().contains('.m3u8');
      final player = await NativePlayer.open(
        {
          'url': station.streamUrl,
          'streamType': isHls ? 'hls' : 'auto',
          'headers': <String, String>{},
          'drm': {'type': 'none'},
        },
        maxHeight: 0,
        muted: _muted,
        audioOnly: true,
      );
      if (_current?.id != station.id) {
        player.dispose().ignore();
        return;
      }
      _player = player;
      if (!_muted && _volume < 1.0) {
        player.setVolume(_volume).ignore();
      }
      _events = player.events.listen(
        _onEvent,
        onError: (_) {
          _buffering = false;
          _playing = false;
          _error = 'Imeshindikana kuunganisha redio hii. Jaribu tena.';
          notifyListeners();
        },
      );
    } catch (_) {
      _buffering = false;
      _playing = false;
      _error = 'Redio hii haipatikani kwa sasa. Jaribu tena.';
      notifyListeners();
    }
  }

  void _onEvent(PlayerEvent event) {
    switch (event) {
      case PlayerStateEvent(:final buffering, :final playing, :final ended):
        _buffering = buffering && _playing;
        if (playing) {
          _buffering = false;
          _error = null;
        }
        if (ended && _playing) {
          _buffering = false;
          _playing = false;
        }
        notifyListeners();
      case PlayerMetadataEvent(:final title):
        if (title.isNotEmpty && title != _nowPlaying) {
          _nowPlaying = title;
          notifyListeners();
        }
      case PlayerErrorEvent(:final message):
        _buffering = false;
        _playing = false;
        _error = message;
        notifyListeners();
      case PlayerSizeEvent():
        break;
    }
  }

  Future<void> togglePlayPause() async {
    if (_current == null) return;
    if (_error != null) {
      await retry();
      return;
    }
    if (_playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> pause() async {
    _playing = false;
    _buffering = false;
    notifyListeners();
    await _player?.pause();
  }

  Future<void> resume() async {
    if (_current == null) return;
    if (_player == null && NativePlayer.supported) {
      await play(_current!, queue: _queue);
      return;
    }
    _playing = true;
    _error = null;
    notifyListeners();
    await _player?.play();
  }

  Future<void> retry() async {
    final station = _current;
    if (station == null) return;
    await _disposePlayer();
    await play(station, queue: _queue);
  }

  Future<void> stop() async {
    _cancelSleepTimer();
    _current = null;
    _playing = false;
    _buffering = false;
    _error = null;
    _nowPlaying = null;
    notifyListeners();
    await _disposePlayer();
  }

  Future<void> next() async {
    if (_queue.isEmpty || _current == null) return;
    final i = _queue.indexWhere((s) => s.id == _current!.id);
    final nextIdx = i < 0 ? 0 : (i + 1) % _queue.length;
    await play(_queue[nextIdx], queue: _queue);
  }

  Future<void> previous() async {
    if (_queue.isEmpty || _current == null) return;
    final i = _queue.indexWhere((s) => s.id == _current!.id);
    final prevIdx = i <= 0 ? _queue.length - 1 : i - 1;
    await play(_queue[prevIdx], queue: _queue);
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    notifyListeners();
    if (_muted) {
      await _player?.setMuted(true);
    } else {
      await _player?.setVolume(_volume);
    }
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    _muted = _volume == 0;
    notifyListeners();
    await _player?.setVolume(_volume);
  }

  Future<void> toggleFavorite(String stationId) async {
    if (!_favorites.remove(stationId)) {
      _favorites.add(stationId);
    }
    notifyListeners();
    await _prefs.setStringList(_kFavorites, _favorites.toList());
  }

  void setSleepTimer(Duration? duration) {
    _cancelSleepTimer();
    if (duration != null) {
      _sleepEndsAt = DateTime.now().add(duration);
      _sleepTimer = Timer(duration, () {
        _sleepEndsAt = null;
        pause();
      });
    }
    notifyListeners();
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
  }

  void _recordRecent(String id) {
    _recentIds.remove(id);
    _recentIds.insert(0, id);
    if (_recentIds.length > 12) _recentIds.removeRange(12, _recentIds.length);
    _prefs.setStringList(_kRecent, _recentIds);
  }

  Future<void> _disposePlayer() async {
    await _events?.cancel();
    _events = null;
    final p = _player;
    _player = null;
    if (p != null) {
      try {
        await p.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _cancelSleepTimer();
    _disposePlayer().ignore();
    super.dispose();
  }
}
