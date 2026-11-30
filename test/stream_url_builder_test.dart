import 'package:flutter_test/flutter_test.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/utils/stream_url_builder.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'server_protocol': 'https',
      'url': 'streams.test',
      'https_port': '443',
      'port': '80',
      'username': 'viewer',
      'password': 'secret',
    });
    await SharedPrefController().initPreferences();
  });

  test('uses HLS for live streams in the web player', () {
    expect(
      contentPlaybackUrl(
        contentId: 42,
        type: 'live',
        preferWebHls: true,
      ),
      'https://streams.test:443/live/viewer/secret/42.m3u8',
    );
  });

  test('keeps TS for native live playback', () {
    expect(
      contentPlaybackUrl(contentId: 42, type: 'live'),
      'https://streams.test:443/live/viewer/secret/42.ts',
    );
  });

  test('keeps MP4 for on-demand playback', () {
    expect(
      contentPlaybackUrl(contentId: 42, type: 'movie'),
      'https://streams.test:443/movie/viewer/secret/42.mp4',
    );
  });
}
