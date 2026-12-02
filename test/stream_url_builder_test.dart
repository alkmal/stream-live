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

  test('encodes credentials as URL path segments', () async {
    SharedPreferences.setMockInitialValues({
      'server_protocol': 'https',
      'url': 'streams.test',
      'https_port': '443',
      'username': 'viewer/name',
      'password': 'secret?#part',
    });
    await SharedPrefController().initPreferences();

    final uri = Uri.parse(
      contentPlaybackUrl(contentId: 42, type: 'movie'),
    );

    expect(
        uri.pathSegments, ['movie', 'viewer/name', 'secret?#part', '42.mp4']);
  });

  test('normalizes relative direct sources against the configured server', () {
    expect(
      directPlaybackUrl('/media/episode 1.mp4'),
      'https://streams.test:443/media/episode%201.mp4',
    );
  });

  test('does not fabricate a playback link without credentials', () async {
    SharedPreferences.setMockInitialValues({
      'server_protocol': 'https',
      'url': 'streams.test',
      'https_port': '443',
      'username': 'viewer',
    });
    await SharedPrefController().initPreferences();

    expect(contentPlaybackUrl(contentId: 42, type: 'series'), isEmpty);
  });
}
