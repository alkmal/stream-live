import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:iptv/Screen/SplashScreen.dart' show operatorModel;
import 'package:iptv/app_material/app_colors.dart';
import 'package:iptv/utils/app_helper.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/model/series_details_model.dart';

const _playbackSessionApi = 'https://streams.alkmal.com/api/playback/session/';

bool hasPlaybackSession() {
  final preferences = SharedPrefController();
  return preferences.isLogined &&
      preferences.name.trim().isNotEmpty &&
      preferences.password.trim().isNotEmpty;
}

class PlaybackSessionLease {
  PlaybackSessionLease({required this.username, required this.id});

  final String username;
  final String id;
  Timer? _timer;
  bool _disposed = false;
  bool _revoked = false;

  void monitor({required VoidCallback onReplaced}) {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_checkStatus(onReplaced));
    });
  }

  Future<void> _checkStatus(VoidCallback onReplaced) async {
    if (_disposed || _revoked) return;
    try {
      final response = await http
          .post(
            Uri.parse('${_playbackSessionApi}status'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'session_id': id}),
          )
          .timeout(const Duration(seconds: 4));
      if (_disposed || _revoked || response.statusCode != 200) return;
      final payload = jsonDecode(response.body);
      if (payload is Map && payload['active'] == false) {
        _revoked = true;
        _timer?.cancel();
        onReplaced();
      }
    } catch (_) {
      // A temporary network failure should not stop an otherwise healthy stream.
    }
  }

  void dispose({bool release = true}) {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    if (!release || _revoked) return;
    unawaited(_release());
  }

  Future<void> _release() async {
    try {
      await http
          .post(
            Uri.parse('${_playbackSessionApi}end'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'session_id': id}),
          )
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }
}

Future<PlaybackSessionLease?> claimPlaybackSession() async {
  final preferences = SharedPrefController();
  if (!hasPlaybackSession()) return null;

  const hex = '0123456789abcdef';
  final random = Random.secure();
  final sessionId =
      List.generate(64, (_) => hex[random.nextInt(hex.length)]).join();
  try {
    final response = await http
        .post(
          Uri.parse('${_playbackSessionApi}start'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'username': preferences.name.trim(),
            'password': preferences.password.trim(),
            'session_id': sessionId,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final payload = jsonDecode(response.body);
    if (response.statusCode == 200 &&
        payload is Map &&
        payload['active'] == true) {
      final username = payload['username']?.toString().trim();
      return PlaybackSessionLease(
        username:
            username?.isNotEmpty == true ? username! : preferences.name.trim(),
        id: sessionId,
      );
    }
  } catch (_) {}

  if (Get.context != null) {
    Get.snackbar(
      'تعذر بدء المشاهدة',
      'تحقق من اتصالك واشتراكك ثم أعد تشغيل المحتوى.',
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(12),
    );
  }
  return null;
}

Future<bool> ensurePlaybackAccess({
  required String type,
  required String url,
  required String title,
  Object? contentId,
  String? extension,
  String? directSource,
  List<Counts>? episodes,
}) async {
  final normalizedType = type.trim().toLowerCase();
  final id = contentId?.toString().trim() ?? '';
  final source = (directSource ?? '').trim();
  if (!{'live', 'movie', 'series'}.contains(normalizedType)) {
    _showUnavailableLink();
    return false;
  }

  if (hasPlaybackSession()) {
    if (url.trim().isEmpty) {
      _showUnavailableLink();
      return false;
    }
    return true;
  }

  if (url.trim().isEmpty && id.isEmpty && source.isEmpty) {
    _showUnavailableLink();
    return false;
  }

  final payload = <String, dynamic>{
    'type': normalizedType,
    'url': url.trim(),
    'title': title.trim(),
    'content_id': id,
    'extension': (extension ?? '').trim(),
    'direct_source': source,
    'episodes': episodes?.map((episode) => episode.toJson()).toList() ?? [],
  };
  await SharedPrefController()
      .updatePendingPlayback(playback: jsonEncode(payload));
  await _showLoginPrompt(title.trim());
  return false;
}

bool hasPendingPlayback() {
  final preferences = SharedPrefController();
  return (preferences.pendingPlayback?.isNotEmpty ?? false) ||
      (preferences.pendingRoute?.isNotEmpty ?? false);
}

String _pendingTitle() {
  final raw = SharedPrefController().pendingPlayback;
  if (raw == null || raw.isEmpty) return '';
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map ? decoded['title']?.toString().trim() ?? '' : '';
  } catch (_) {
    return '';
  }
}

Future<void> _showLoginPrompt(String title) async {
  if (_loginPromptOpen || Get.context == null) return;
  _loginPromptOpen = true;
  final contentTitle = title.isEmpty ? 'هذا المحتوى' : '«$title»';
  try {
    await Get.dialog<void>(
      AlertDialog(
        icon: const Icon(Icons.lock_outline_rounded,
            color: AppColors.primryColor, size: 34),
        title: const Text('تسجيل الدخول لمتابعة المشاهدة'),
        content: Text(
          'لمتابعة $contentTitle، سجّل الدخول أو أنشئ حسابًا جديدًا. حفظنا رابط التشغيل وسنفتح المشغل تلقائيًا بعد الدخول.',
          textAlign: TextAlign.center,
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Get.back();
                    Get.toNamed('/LoginScreen');
                  },
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('تسجيل الدخول'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Get.back();
                    Get.toNamed('/RegisterScreen');
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('إنشاء حساب جديد'),
                ),
                TextButton(
                  onPressed: Get.back,
                  child: const Text('لاحقًا'),
                ),
              ],
            ),
          ),
        ],
      ),
      barrierDismissible: true,
    );
  } finally {
    _loginPromptOpen = false;
  }
}

bool _loginPromptOpen = false;

void _showUnavailableLink() {
  Get.snackbar(
    'رابط التشغيل غير متوفر',
    'حدّث قائمة المحتوى أو اختر عنصرًا آخر ثم أعد المحاولة.',
    snackPosition: SnackPosition.BOTTOM,
    margin: const EdgeInsets.all(12),
  );
}

class PlaybackStoppedNotice extends StatelessWidget with AppHelper {
  const PlaybackStoppedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF11151C),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 64),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'تم إيقاف البث هنا لأنه فُتح في مكان آخر',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'يسمح هذا الاشتراك بجلسة مشاهدة واحدة. للمشاهدة من المكانين في الوقت نفسه، تحتاج إلى اشتراك آخر.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  if (operatorModel?.data != null) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => contactDialog(),
                      child: const Text('تواصل معنا للاشتراك'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PendingPlaybackNotice extends StatelessWidget {
  const PendingPlaybackNotice({super.key});

  @override
  Widget build(BuildContext context) {
    if (!hasPendingPlayback()) return const SizedBox.shrink();
    final title = _pendingTitle();
    final item = title.isEmpty ? 'المحتوى' : '«$title»';
    return Card(
      color: AppColors.primryColor.withValues(alpha: .08),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.play_circle_outline_rounded,
                color: AppColors.primryColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'سجّل الدخول لإكمال مشاهدة $item. حفظنا الرابط وسنرجعك للمشغل بعد الدخول أو إنشاء الحساب.',
                textAlign: TextAlign.start,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
