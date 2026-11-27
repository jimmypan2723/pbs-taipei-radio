import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:volume_controller/volume_controller.dart';

void main() {
  runApp(const MyRadioApp());
}

class MyRadioApp extends StatelessWidget {
  const MyRadioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const RadioScreen(),
    );
  }
}

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key});

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();

  // 警廣台北台 TPS 串流網址
  final String radioUrl = "https://stream.pbs.gov.tw/live/TPS/playlist.m3u8";

  String statusText = "初始化中...";
  bool _isPlaying = false;
  bool _isLoading = false;
  
  double _volume = 1.0;

  @override
  void initState() {
    super.initState();
    _initSystemVolumeAndRadio();
  }

  Future<void> _initSystemVolumeAndRadio() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration.music(),
      );

      // 顯示 Android 系統音量提示
      VolumeController.instance.showSystemUI = true;

      // 取得目前系統音量
      _volume = await VolumeController.instance.getVolume();

      // 監聽系統音量變化
      VolumeController.instance.addListener((volume) {
        if (!mounted) return;

        setState(() {
          _volume = volume;
        });
      });

      // 監聽播放器狀態
      _audioPlayer.playerStateStream.listen((state) {
        if (!mounted) return;

        setState(() {
          _isPlaying = state.playing;
          _isLoading =
              state.processingState == ProcessingState.loading ||
              state.processingState == ProcessingState.buffering;

          switch (state.processingState) {
            case ProcessingState.idle:
              statusText = "等待載入";
              break;
            case ProcessingState.loading:
              statusText = "警廣串流載入中...";
              break;
            case ProcessingState.buffering:
              statusText = "連線緩衝中...";
              break;
            case ProcessingState.ready:
              statusText = state.playing
                  ? "📻 警廣台北台 播放中"
                  : "已暫停";
              break;
            case ProcessingState.completed:
              statusText = "串流結束";
              break;
          }
        });
      });

      // 監聽錯誤事件
      _audioPlayer.playbackEventStream.listen(
        (event) {},
        onError: (Object e, StackTrace st) {
          debugPrint("【播放出錯】: $e");
          if (mounted) {
            setState(() {
              statusText = "播放出錯 (Source Error)";
              _isLoading = false;
            });
          }
        },
      );

      // 自動連線
      if (!mounted) return;

      setState(() {
        _isLoading = true;
        statusText = "自動連線中...";
      });

      await _audioPlayer.setAudioSource(
        AudioSource.uri(Uri.parse(radioUrl)),
      );

      await _audioPlayer.play();

      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

    } catch (e) {
      debugPrint("初始化失敗: $e");

      if (!mounted) return;

      setState(() {
        statusText = "連線失敗: $e";
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    VolumeController.instance.removeListener();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_isLoading) return;

    try {
      if (_isPlaying) {
        await _audioPlayer.pause();
      } else {
        if (_audioPlayer.processingState == ProcessingState.idle || 
            _audioPlayer.processingState == ProcessingState.completed) {
          await _initSystemVolumeAndRadio();
        } else {
          await _audioPlayer.play();
        }
      }
    } catch (e) {
      debugPrint("【控制錯誤】: $e");
    }
  }

  Future<void> _changeSystemVolume(double newVolume) async {
    if (!mounted) return;

    setState(() {
      _volume = newVolume;
    });

    await VolumeController.instance.setVolume(newVolume);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("警廣台北台線上聽"),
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
                const AssetImage("assets/images/background.jpg"),
                width: 1080,
              ),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              colorFilter: ColorFilter.mode(
                Colors.black.withOpacity(0.6),
                BlendMode.darken,
              ),
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.4),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Icon(
                              _isPlaying ? Icons.radio : Icons.radio_button_off,
                              size: 64,
                              color: _isPlaying ? Colors.greenAccent : Colors.blueAccent,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[800]!),
                            ),
                            child: Text(
                              statusText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.amberAccent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),
                          ElevatedButton.icon(
                            onPressed: _isLoading ? null : _togglePlay,
                            icon: _isLoading 
                                ? const SizedBox(
                                    width: 20, 
                                    height: 20, 
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)
                                  )
                                : Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                            label: Text(_isPlaying ? "暫停" : "開始播放"),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(200, 50),
                              backgroundColor: _isPlaying ? Colors.redAccent : Colors.blueAccent,
                              foregroundColor: Colors.white,
                              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                            ),
                          ),
                        ],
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
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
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
                                value: _volume,
                                min: 0.0,
                                max: 1.0,
                                activeColor: Colors.blueAccent,
                                inactiveColor: Colors.white24,
                                onChanged: (value) {
                                  _changeSystemVolume(value);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            "${(_volume * 100).toInt()}%",
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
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