import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:volume_controller/volume_controller.dart';

import 'radio_audio_handler.dart';

late final RadioAudioHandler _audioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  _audioHandler = await AudioService.init(
    builder: RadioAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId:
          'io.github.jimmypan2723.pbs_taipei_radio.channel.audio',
      androidNotificationChannelName: 'PBS Taipei Radio',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  runApp(const PbsTaipeiRadioApp());
}

class PbsTaipeiRadioApp extends StatelessWidget {
  const PbsTaipeiRadioApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PBS Taipei Radio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        home: const RadioScreen(),
      );
}

typedef MyRadioApp = PbsTaipeiRadioApp;

class RadioStation {
  final String id;
  final String name;
  final String subtitle;
  final String streamUrl;

  const RadioStation({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.streamUrl,
  });
}

class ParsedTrack {
  final String raw;
  final String? artist;
  final String title;

  const ParsedTrack({
    required this.raw,
    required this.title,
    this.artist,
  });

  String get displayText =>
      artist != null && artist!.isNotEmpty ? '$artist - $title' : title;
}

class StreamTrackParser {
  static final List<RegExp> _delimiters = [
    RegExp(r'\s+[-–—|｜/／]\s+'),
    RegExp(r'\s*[-–—]\s*'),
  ];

  static final List<RegExp> _ignoredPatterns = [
    RegExp(
      r'^(unknown|none|null|n/a|live|stream|untitled)$',
      caseSensitive: false,
    ),
    RegExp(
      r'^(tps|警廣|警察廣播電台|台北台)$',
      caseSensitive: false,
    ),
    RegExp(
      r'(廣告|宣導|贊助|報時|台呼|氣象|路況|節目預告)',
      caseSensitive: false,
    ),
  ];

  static ParsedTrack? parseFromRaw(String? rawInput) {
    if (rawInput == null) return null;

    final cleaned = rawInput
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.isEmpty || _isAdOrNoise(cleaned)) {
      return null;
    }

    for (final pattern in _delimiters) {
      final match = pattern.firstMatch(cleaned);
      if (match != null) {
        final left = cleaned.substring(0, match.start).trim();
        final right = cleaned.substring(match.end).trim();
        if (left.isNotEmpty && right.isNotEmpty) {
          return ParsedTrack(
            raw: cleaned,
            artist: left,
            title: right,
          );
        }
      }
    }

    return ParsedTrack(
      raw: cleaned,
      title: cleaned,
    );
  }

  static bool _isAdOrNoise(String text) {
    if (text.length < 2) return true;
    return _ignoredPatterns.any((pattern) => pattern.hasMatch(text));
  }
}

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key});

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  final List<RadioStation> _stations = const [
    RadioStation(
      id: 'pbs_tps',
      name: '警廣台北台',
      subtitle: 'PBS TPS 直播',
      streamUrl: 'https://stream.pbs.gov.tw/live/TPS/playlist.m3u8',
    ),
    RadioStation(
      id: 'rtl_80er',
      name: '104.6 RTL 80er',
      subtitle: 'Das Beste der 80er',
      streamUrl: 'https://stream.104.6rtl.com/rtl-80er/mp3-192/play.mp3',
    ),
  ];

  int _selectedStationIndex = 0;
  RadioStation get _currentStation => _stations[_selectedStationIndex];

  String currentSong = '等待歌曲資訊...';
  String? currentArtist;
  double _volume = 1.0;
  List<String> songHistory = [];

  StreamSubscription? _mediaItemSub;

  @override
  void initState() {
    super.initState();
    _loadSongHistory();
    _listenMediaItem();
    _initVolumeAndAutoPlay();
  }

  Future<void> _loadSongHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('radio_song_history') ?? [];
    if (!mounted) return;
    setState(() {
      songHistory = saved.take(5).toList();
    });
  }

  Future<void> _saveSongHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('radio_song_history', songHistory);
  }

  void _listenMediaItem() {
    _mediaItemSub = _audioHandler.mediaItem.listen((item) {
      if (item == null || item.extras?['nowPlaying'] != true) return;
      final candidate = item.artist != null && item.artist!.isNotEmpty
          ? '${item.artist} - ${item.title}'
          : item.title;
      _applyParsedCandidate(candidate);
    });
  }

  void _applyParsedCandidate(String? rawText) {
    final parsed = StreamTrackParser.parseFromRaw(rawText);
    if (parsed == null || !mounted) return;

    final display = parsed.displayText;
    if (currentSong == parsed.title && currentArtist == parsed.artist) {
      return;
    }

    setState(() {
      currentArtist = parsed.artist;
      currentSong = parsed.title;
    });

    _addSongToHistory(display);
  }

  void _addSongToHistory(String song) {
    final cleanedSong = song.trim();
    if (cleanedSong.isEmpty) return;

    setState(() {
      songHistory.removeWhere(
        (item) => item.toLowerCase() == cleanedSong.toLowerCase(),
      );
      songHistory.insert(0, cleanedSong);
      if (songHistory.length > 5) {
        songHistory = songHistory.take(5).toList();
      }
    });

    _saveSongHistory();
  }

  Future<void> _clearHistory() async {
    setState(() {
      songHistory.clear();
    });
    await _saveSongHistory();
  }

  Future<void> _initVolumeAndAutoPlay() async {
    VolumeController.instance.showSystemUI = true;
    _volume = await VolumeController.instance.getVolume();
    if (mounted) setState(() {});
    VolumeController.instance.addListener((volume) {
      if (mounted) setState(() => _volume = volume);
    });
    await _play();
  }

  Future<void> _requestNotificationPermission() async {
    if ((await Permission.notification.status).isDenied) {
      await Permission.notification.request();
    }
  }

  Future<void> _play() async {
    await _requestNotificationPermission();
    try {
      await _audioHandler.play();
    } catch (_) {}
  }

  Future<void> _pause() async {
    try {
      await _audioHandler.pause();
    } catch (_) {}
  }

  Future<void> _retry() async {
    await _requestNotificationPermission();
    try {
      await _audioHandler.retry();
    } catch (_) {}
  }

  Future<void> _selectStation(int index) async {
    if (index == _selectedStationIndex) return;
    setState(() {
      _selectedStationIndex = index;
      currentSong = '等待歌曲資訊...';
      currentArtist = null;
    });
    await _requestNotificationPermission();
    try {
      await _audioHandler.switchStation(
        streamUrl: _currentStation.streamUrl,
        stationName: _currentStation.name,
        stationSubtitle: _currentStation.subtitle,
      );
    } catch (_) {}
  }

  Future<void> _changeSystemVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    setState(() => _volume = clamped);
    await VolumeController.instance.setVolume(clamped);
  }

  @override
  void dispose() {
    _mediaItemSub?.cancel();
    VolumeController.instance.removeListener();
    super.dispose();
  }

  String _statusText(PlaybackState s) {
    if (s.errorMessage != null) return s.errorMessage!;
    switch (s.processingState) {
      case AudioProcessingState.idle:
        return '已停止，點播放開始收聽';
      case AudioProcessingState.loading:
        return '${_currentStation.name} 串流載入中...';
      case AudioProcessingState.buffering:
        return '連線緩衝中...';
      case AudioProcessingState.ready:
        return s.playing
            ? '📻 ${_currentStation.name} 播放中'
            : '已暫停';
      case AudioProcessingState.completed:
        return '串流結束，請重新連線';
      case AudioProcessingState.error:
        return '播放出錯，請檢查網路後重試';
    }
  }

  Widget _buildStationSelector() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: List.generate(_stations.length, (index) {
          final station = _stations[index];
          final isSelected = index == _selectedStationIndex;

          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: index == 0 ? 0 : 4,
                right: index == _stations.length - 1 ? 0 : 4,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _selectStation(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.blueAccent.withValues(alpha: 0.75)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? Colors.amberAccent
                          : Colors.white12,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        station.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        station.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSelected
                              ? Colors.amberAccent
                              : Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildSongHistory() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history, color: Colors.amberAccent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '最近播放紀錄',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${songHistory.length}/5',
                style: const TextStyle(color: Colors.white60),
              ),
              if (songHistory.isNotEmpty)
                IconButton(
                  tooltip: '清除紀錄',
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.white60,
                    size: 20,
                  ),
                  onPressed: _clearHistory,
                ),
            ],
          ),
          const Divider(color: Colors.white24),
          if (songHistory.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  '尚未收到歌曲資訊\n播放時會自動累積紀錄',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            )
          else
            ...songHistory.asMap().entries.map((entry) {
              final index = entry.key;
              final song = entry.value;

              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor:
                      index == 0 ? Colors.blueAccent : Colors.white12,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                title: Text(
                  song,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: index == 0 ? Colors.amberAccent : Colors.white,
                    fontWeight:
                        index == 0 ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                subtitle: index == 0
                    ? const Text(
                        '最新收到',
                        style: TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 11,
                        ),
                      )
                    : null,
                trailing: index == 0
                    ? const Icon(
                        Icons.music_note,
                        color: Colors.amberAccent,
                        size: 18,
                      )
                    : null,
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${_currentStation.name} 線上聽'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: SizedBox.expand(
        child: Container(
          decoration: BoxDecoration(
            image: DecorationImage(
              image: ResizeImage(
                const AssetImage('assets/images/background.jpg'),
                width: 1080,
              ),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.6),
                BlendMode.darken,
              ),
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(
                      left: 36,
                      right: 72,
                      top: 16,
                      bottom: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: StreamBuilder<PlaybackState>(
                        stream: _audioHandler.playbackState,
                        builder: (context, snapshot) {
                          final state =
                              snapshot.data ?? _audioHandler.playbackState.value;
                          final playing = state.playing;
                          final loading = state.processingState ==
                                  AudioProcessingState.loading ||
                              state.processingState ==
                                  AudioProcessingState.buffering;
                          final hasError = state.errorMessage != null ||
                              state.processingState ==
                                  AudioProcessingState.error;

                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(height: 20),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Icon(
                                  playing
                                      ? Icons.radio
                                      : Icons.radio_button_off,
                                  size: 64,
                                  color: playing
                                      ? Colors.greenAccent
                                      : Colors.blueAccent,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildStationSelector(),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Text(
                                  _statusText(state),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amberAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(
                                      Icons.music_note,
                                      color: Colors.amberAccent,
                                      size: 28,
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      '目前播放歌曲',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      currentSong,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (currentArtist != null &&
                                        currentArtist!.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        '歌手：$currentArtist',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Colors.amberAccent,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 24),
                              ElevatedButton.icon(
                                onPressed: loading
                                    ? null
                                    : hasError
                                        ? _retry
                                        : playing
                                            ? _pause
                                            : _play,
                                icon: loading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        hasError
                                            ? Icons.refresh
                                            : playing
                                                ? Icons.pause
                                                : Icons.play_arrow,
                                      ),
                                label: Text(
                                  hasError
                                      ? '重新連線'
                                      : playing
                                          ? '暫停'
                                          : '開始播放',
                                ),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(200, 50),
                                  backgroundColor: hasError
                                      ? Colors.orangeAccent
                                      : playing
                                          ? Colors.redAccent
                                          : Colors.blueAccent,
                                  foregroundColor: Colors.white,
                                  textStyle: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                ),
                              ),
                              _buildSongHistory(),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _volume == 0
                                ? Icons.volume_off
                                : _volume < 0.5
                                    ? Icons.volume_down
                                    : Icons.volume_up,
                            color: Colors.white70,
                            size: 20,
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 150,
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                value: _volume.clamp(0.0, 1.0),
                                min: 0.0,
                                max: 1.0,
                                activeColor: Colors.blueAccent,
                                inactiveColor: Colors.white24,
                                onChanged: _changeSystemVolume,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '${(_volume * 100).toInt()}%',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
