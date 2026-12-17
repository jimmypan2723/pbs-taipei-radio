import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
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

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key});
  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  double _volume = 1.0;

  @override
  void initState() {
    super.initState();
    _initVolumeAndAutoPlay();
  }

  Future<void> _initVolumeAndAutoPlay() async {
    VolumeController.instance.showSystemUI = true;
    _volume = await VolumeController.instance.getVolume();
    if (mounted) setState(() {});
    VolumeController.instance.addListener((volume) {
      if (mounted) setState(() => _volume = volume);
    });
    await _play(); // original behaviour: auto-connect on launch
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

  Future<void> _retry() async {
    await _requestNotificationPermission();
    try {
      await _audioHandler.retry();
    } catch (_) {}
  }

  @override
  void dispose() {
    VolumeController.instance.removeListener();
    super.dispose(); // playback continues in background via audio_service
  }

  String _statusText(PlaybackState s) {
    if (s.errorMessage != null) return s.errorMessage!;
    switch (s.processingState) {
      case AudioProcessingState.idle:
        return '已停止，點播放開始收聽';
      case AudioProcessingState.loading:
        return '警廣串流載入中...';
      case AudioProcessingState.buffering:
        return '連線緩衝中...';
      case AudioProcessingState.ready:
        return s.playing ? '📻 警廣臺北 FM 94.3 播放中' : '已暫停';
      case AudioProcessingState.completed:
        return '串流結束，請重新連線';
      case AudioProcessingState.error:
        return '播放出錯，請檢查網路後重試';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('警廣臺北 FM 94.3'),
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
                  width: 1080),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              colorFilter: ColorFilter.mode(
                  Colors.black.withValues(alpha: 0.6), BlendMode.darken),
            ),
          ),
          child: SafeArea(
            child: Stack(children: [
              Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 48, vertical: 16),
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
                            state.processingState == AudioProcessingState.error;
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
                                        : Colors.blueAccent),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 12),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.grey[800]!),
                                ),
                                child: Text(_statusText(state),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amberAccent)),
                              ),
                              const SizedBox(height: 30),
                              ElevatedButton.icon(
                                onPressed: loading
                                    ? null
                                    : () => playing
                                        ? _audioHandler.pause()
                                        : _play(),
                                icon: loading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white))
                                    : Icon(playing
                                        ? Icons.pause
                                        : Icons.play_arrow),
                                label: Text(playing ? '暫停' : '開始播放'),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(200, 50),
                                  backgroundColor: playing
                                      ? Colors.redAccent
                                      : Colors.blueAccent,
                                  foregroundColor: Colors.white,
                                  textStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30)),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _audioHandler.stop(),
                                      icon: const Icon(Icons.stop),
                                      label: const Text('停止'),
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          side: const BorderSide(
                                              color: Colors.white54),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(30))),
                                    ),
                                    const SizedBox(width: 12),
                                    OutlinedButton.icon(
                                      onPressed: loading ? null : _retry,
                                      icon: const Icon(Icons.refresh),
                                      label: Text(hasError ? '重試連線' : '重新連線'),
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          side: const BorderSide(
                                              color: Colors.white54),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(30))),
                                    ),
                                  ]),
                            ]);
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
                    padding:
                        const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          _volume == 0
                              ? Icons.volume_off
                              : _volume < 0.5
                                  ? Icons.volume_down
                                  : Icons.volume_up,
                          color: Colors.white70,
                          size: 20),
                      const SizedBox(height: 10),
                      SizedBox(
                          height: 150,
                          child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                  value: _volume,
                                  min: 0,
                                  max: 1,
                                  activeColor: Colors.blueAccent,
                                  inactiveColor: Colors.white24,
                                  onChanged: (v) async {
                                    setState(() => _volume = v);
                                    await VolumeController.instance
                                        .setVolume(v);
                                  }))),
                      const SizedBox(height: 10),
                      Text('${(_volume * 100).toInt()}%',
                          style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
