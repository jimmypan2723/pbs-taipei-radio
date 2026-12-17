import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// The single station this app plays: Police Radio Station Taipei
/// (警察廣播電臺臺北分臺), FM 94.3.
const String kStationNameZh = '警廣臺北';
const String kStationNameEn = 'PBS Taipei Radio';
const String kStationFullNameZh = '警察廣播電臺臺北分臺';
const String kStationFrequency = 'FM 94.3';
const String kStreamUrl = 'https://stream.pbs.gov.tw/live/TPS/playlist.m3u8';

final MediaItem kStationMediaItem = MediaItem(
  id: kStreamUrl,
  title: '$kStationNameZh $kStationFrequency',
  artist: kStationFullNameZh,
  album: 'PBS Taipei Radio',
  // A live stream has no fixed duration.
  duration: null,
  extras: const {'isLive': true},
);

/// Audio handler that owns the [AudioPlayer] so playback continues in the
/// background with a media notification (via audio_service).
class RadioAudioHandler extends BaseAudioHandler {
  RadioAudioHandler() {
    mediaItem.add(kStationMediaItem);
    _player.playbackEventStream.listen(
      (_) => _broadcastState(),
      onError: (Object error, StackTrace stackTrace) {
        _lastError = '串流播放發生錯誤，請檢查網路後再試一次。';
        _broadcastState();
      },
    );
    _broadcastState();
  }

  final AudioPlayer _player = AudioPlayer();
  bool _sourceLoaded = false;
  String? _lastError;

  String? get lastError => _lastError;

  Future<void> _ensureSourceLoaded() async {
    if (_sourceLoaded) return;
    await _player.setUrl(kStreamUrl);
    _sourceLoaded = true;
  }

  @override
  Future<void> play() async {
    _lastError = null;
    _broadcastState();
    try {
      await _ensureSourceLoaded();
      await _player.play();
    } catch (_) {
      _sourceLoaded = false;
      _lastError = '無法連線到電臺串流，請檢查網路後再試一次。';
      _broadcastState();
      rethrow;
    }
  }

  /// Reload the live stream from scratch (used by the retry button).
  Future<void> retry() async {
    _sourceLoaded = false;
    await _player.stop();
    await play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _sourceLoaded = false;
    _lastError = null;
    _broadcastState();
    await super.stop();
  }

  void _broadcastState() {
    final playing = _player.playing;
    playbackState.add(
      PlaybackState(
        controls: [
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.play,
          MediaAction.pause,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1],
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        errorMessage: _lastError,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }
}
