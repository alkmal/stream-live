import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iptv/Screen/HomeScreen.dart';
import 'package:iptv/Screen/bn_screens/live_screen.dart';
import 'package:iptv/Screen/player_screen/player_screen.dart';
import 'package:iptv/model/series_details_model.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/utils/stream_url_builder.dart';

String currentAppRoute() {
  if (kIsWeb) {
    final fragment = Uri.base.fragment;
    if (fragment.startsWith('/')) {
      return fragment;
    }
  }
  return Get.currentRoute;
}

bool isProtectedFriendlyRoute(String route) {
  return route.startsWith('/live/') ||
      route.startsWith('/movie/') ||
      route.startsWith('/series/') ||
      route.startsWith('/edu') ||
      route.startsWith('/course/') ||
      route.startsWith('/unit/') ||
      route.startsWith('/lesson/') ||
      route.startsWith('/exam/');
}

Future<void> savePendingRoute(String route) async {
  if (route.isEmpty ||
      route == '/' ||
      route == '/SplashScreen' ||
      route == '/LoginScreen' ||
      route == '/HomeScreen') {
    return;
  }
  await SharedPrefController().updatePendingRoute(pendingRoute: route);
}

Future<void> saveCurrentRouteAsPending() async {
  final route = currentAppRoute();
  if (isProtectedFriendlyRoute(route)) {
    await savePendingRoute(route);
  }
}

Future<void> openPendingRouteOrHome() async {
  final preferences = SharedPrefController();
  final rawPlayback = preferences.pendingPlayback;
  if (rawPlayback != null && rawPlayback.isNotEmpty) {
    await preferences.clearPendingPlayback();
    try {
      final decoded = jsonDecode(rawPlayback);
      if (decoded is Map) {
        final payload = Map<String, dynamic>.from(decoded);
        final type = payload['type']?.toString() ?? '';
        final title = payload['title']?.toString() ?? '';
        final contentId = payload['content_id']?.toString() ?? '';
        final extension = payload['extension']?.toString() ?? '';
        final directSource = directPlaybackUrl(payload['direct_source']);
        final savedUrl = payload['url']?.toString() ?? '';
        final url = directSource.isNotEmpty
            ? directSource
            : contentId.isNotEmpty
                ? contentPlaybackUrl(
                    contentId: contentId,
                    type: type,
                    extension: extension.isEmpty ? null : extension,
                  )
                : savedUrl;

        if (url.isNotEmpty && type == 'live') {
          await preferences.updateLastUrl(lastUrl: url);
          await preferences.updateStreamName(streamName: title);
          Get.offAll(() => LiveScreen(url: url, name: title));
          _showPlaybackResumedNotice();
          return;
        }
        if (url.isNotEmpty && (type == 'movie' || type == 'series')) {
          final rawEpisodes = payload['episodes'];
          final episodes = rawEpisodes is List
              ? rawEpisodes
                  .whereType<Map>()
                  .map((episode) => Counts.fromJson(
                        Map<String, dynamic>.from(episode),
                      ))
                  .toList()
              : <Counts>[];
          Get.offAll(
            () => PlayerScreen(
              videoUrl: url,
              title: title,
              episodes: type == 'series' ? episodes : null,
            ),
          );
          _showPlaybackResumedNotice();
          return;
        }
      }
    } catch (_) {}
  }

  final pendingRoute = preferences.pendingRoute;
  if (pendingRoute != null &&
      pendingRoute.isNotEmpty &&
      isProtectedFriendlyRoute(pendingRoute)) {
    await preferences.clearPendingRoute();
    Get.offAllNamed(pendingRoute);
    _showPlaybackResumedNotice();
    return;
  }
  Get.offAll(() => const HomeScreen());
}

void _showPlaybackResumedNotice() {
  Get.rawSnackbar(
    title: 'تم تسجيل الدخول',
    message: 'أعدنا فتح المحتوى الذي حفظته. يمكنك متابعة التشغيل الآن.',
    snackPosition: SnackPosition.TOP,
    margin: const EdgeInsets.all(12),
    duration: const Duration(seconds: 4),
  );
}
