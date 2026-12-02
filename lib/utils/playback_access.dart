import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iptv/app_material/app_colors.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/model/series_details_model.dart';

bool hasPlaybackSession() {
  final preferences = SharedPrefController();
  return preferences.isLogined &&
      preferences.name.trim().isNotEmpty &&
      preferences.password.trim().isNotEmpty;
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
