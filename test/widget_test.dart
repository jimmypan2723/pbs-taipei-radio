import 'package:flutter_test/flutter_test.dart';
import 'package:my_radio_app/radio_audio_handler.dart';

void main() {
  test('single PBS Taipei station is configured', () {
    expect(kStationNameEn, 'PBS Taipei Radio');
    expect(kStationFrequency, 'FM 94.3');
    expect(kStreamUrl, 'https://stream.pbs.gov.tw/live/TPS/playlist.m3u8');
    expect(kStationMediaItem.title, contains('FM 94.3'));
  });
}
