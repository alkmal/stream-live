import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:iptv/controller/edu_controller.dart';
import 'package:iptv/model/edu_lesson_model.dart';
import 'package:iptv/Widget/web_hls_player.dart';
import 'package:iptv/utils/friendly_routes.dart';
import 'package:iptv/utils/share_content.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart' as iframe;

class LessonPlayerScreen extends StatefulWidget {
  final EduLesson lesson;
  final List<EduLesson> allLessons;
  final int initialIndex;

  const LessonPlayerScreen({
    super.key,
    required this.lesson,
    required this.allLessons,
    required this.initialIndex,
  });

  @override
  State<LessonPlayerScreen> createState() => _LessonPlayerScreenState();
}

class _LessonPlayerScreenState extends State<LessonPlayerScreen> {
  late EduController _edu;
  YoutubePlayerController? _ytController;
  iframe.YoutubePlayerController? _webYoutubeController;
  StreamSubscription<iframe.YoutubeVideoState>? _webYoutubeProgress;
  VideoPlayerController? _videoController;
  String? _webDirectVideoUrl;
  String? _videoError;
  late int _currentIndex;
  late EduLesson _currentLesson;
  bool _markedWatched = false;

  @override
  void initState() {
    super.initState();
    _edu = Get.isRegistered<EduController>()
        ? Get.find<EduController>()
        : Get.put(EduController());
    _currentIndex = widget.initialIndex;
    _currentLesson = widget.lesson;
    _initPlayer();
  }

  void _initPlayer() {
    _ytController?.dispose();
    _ytController = null;
    final oldWebYoutubeController = _webYoutubeController;
    _webYoutubeController = null;
    unawaited(_webYoutubeProgress?.cancel());
    _webYoutubeProgress = null;
    if (oldWebYoutubeController != null) {
      unawaited(oldWebYoutubeController.close());
    }
    final oldVideoController = _videoController;
    _videoController = null;
    if (oldVideoController != null) {
      oldVideoController.removeListener(_handleVideoProgress);
      unawaited(oldVideoController.dispose());
    }
    _videoError = null;
    _webDirectVideoUrl = null;
    _markedWatched = false;

    final directVideoUrl = _resolveDirectVideoUrl();
    if (directVideoUrl != null) {
      if (kIsWeb) {
        _webDirectVideoUrl = directVideoUrl;
      } else {
        _initializeDirectVideo(directVideoUrl);
      }
    } else if (kIsWeb && _currentLesson.youtubeId != null) {
      final controller = iframe.YoutubePlayerController.fromVideoId(
        videoId: _currentLesson.youtubeId!,
        autoPlay: true,
        params: const iframe.YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          enableCaption: false,
          privacyEnhancedMode: true,
        ),
      );
      _webYoutubeController = controller;
      _webYoutubeProgress = controller.videoStateStream.listen((state) {
        if (_markedWatched || !mounted) return;
        final duration = controller.value.metaData.duration;
        if (duration.inMilliseconds > 0 &&
            state.position.inMilliseconds >= duration.inMilliseconds / 2) {
          _markedWatched = true;
          _edu.markLessonWatched(_currentLesson.id);
        }
      });
    } else if (_currentLesson.isYoutube && _currentLesson.youtubeId != null) {
      _ytController = YoutubePlayerController(
        initialVideoId: _currentLesson.youtubeId!,
        flags: const YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          enableCaption: false,
        ),
      );
      _ytController!.addListener(_handleYoutubeProgress);
    }
  }

  String? _resolveDirectVideoUrl() {
    final videoFile = _currentLesson.videoFile?.trim();
    if (videoFile != null && videoFile.isNotEmpty) return videoFile;

    final lessonLink = _currentLesson.lessonLink?.trim();
    if (lessonLink != null &&
        lessonLink.isNotEmpty &&
        !_looksLikeYoutube(lessonLink)) {
      // VI and LI lesson URLs are supplied as direct media links by the API.
      return lessonLink;
    }

    final backupLink = _currentLesson.backupLink?.trim();
    if (backupLink != null &&
        backupLink.isNotEmpty &&
        !_looksLikeYoutube(backupLink)) {
      return backupLink;
    }
    return null;
  }

  bool _looksLikeYoutube(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return host == 'youtu.be' ||
        host.endsWith('.youtube.com') ||
        host == 'youtube.com' ||
        host.endsWith('.youtube-nocookie.com');
  }

  void _initializeDirectVideo(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      _videoError = 'رابط الفيديو غير صالح';
      return;
    }

    final controller = VideoPlayerController.networkUrl(uri);
    _videoController = controller;
    controller.addListener(_handleVideoProgress);
    controller.initialize().then((_) {
      if (mounted && identical(_videoController, controller)) setState(() {});
    }).catchError((Object error) {
      if (mounted && identical(_videoController, controller)) {
        setState(() => _videoError = 'تعذّر تشغيل الفيديو: $error');
      }
    });
  }

  void _handleVideoProgress() {
    if (_markedWatched || !mounted) return;
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    final duration = controller.value.duration;
    if (duration.inMilliseconds > 0 &&
        controller.value.position.inMilliseconds >=
            duration.inMilliseconds / 2) {
      _markedWatched = true;
      _edu.markLessonWatched(_currentLesson.id);
    }
  }

  void _handleYoutubeProgress() {
    if (_markedWatched || !mounted) return;
    final controller = _ytController;
    if (controller == null) return;

    final duration = controller.metadata.duration;
    final position = controller.value.position;
    if (duration.inSeconds <= 0) return;

    if (position.inMilliseconds >= duration.inMilliseconds / 2) {
      _markedWatched = true;
      _edu.markLessonWatched(_currentLesson.id);
    }
  }

  void _navigateLesson(int newIndex) {
    if (newIndex < 0 || newIndex >= widget.allLessons.length) return;
    setState(() {
      _currentIndex = newIndex;
      _currentLesson = widget.allLessons[newIndex];
      _initPlayer();
    });
  }

  @override
  void dispose() {
    _ytController?.dispose();
    unawaited(_webYoutubeProgress?.cancel());
    final webYoutubeController = _webYoutubeController;
    if (webYoutubeController != null) unawaited(webYoutubeController.close());
    final videoController = _videoController;
    if (videoController != null) {
      videoController.removeListener(_handleVideoProgress);
      unawaited(videoController.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final webDirectVideoUrl = _webDirectVideoUrl;
    if (webDirectVideoUrl != null) {
      return _buildScaffold(
        _buildPlayerFrame(
          WebHlsPlayer(
            key: ValueKey(_currentLesson.id),
            url: webDirectVideoUrl,
            title: _currentLesson.name,
            isLive: false,
          ),
        ),
      );
    }

    final videoController = _videoController;
    if (videoController != null) {
      return _buildScaffold(_buildDirectVideoPlayer(videoController));
    }

    final webYoutubeController = _webYoutubeController;
    if (webYoutubeController != null) {
      return _buildScaffold(
        _buildPlayerFrame(
          iframe.YoutubePlayer(
            controller: webYoutubeController,
            aspectRatio: 16 / 9,
          ),
        ),
      );
    }

    if (kIsWeb || _ytController == null) {
      return _buildScaffold(_buildUnavailablePlayer());
    }

    return YoutubePlayerBuilder(
      player: YoutubePlayer(
        controller: _ytController!,
        showVideoProgressIndicator: true,
        progressColors: const ProgressBarColors(
          playedColor: Color(0xFF6C63FF),
          handleColor: Color(0xFF6C63FF),
        ),
      ),
      builder: (ctx, player) {
        return _buildScaffold(player);
      },
    );
  }

  Widget _buildScaffold(Widget player) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1117),
      body: SafeArea(
        child: Column(
          children: [
            _withVideoBackButton(player),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new,
                            color: Colors.white),
                        onPressed: () => Get.back(),
                      ),
                      Expanded(
                        child: Text(
                          _currentLesson.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'مشاركة الدرس',
                        icon: const Icon(Icons.share_rounded,
                            color: Colors.white70),
                        onPressed: () => shareAppRoute(
                          route: eduLessonRoute(_currentLesson),
                          title: _currentLesson.name,
                          context: context,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildNavigationBar(),
                  const SizedBox(height: 16),
                  _buildInfoCard(),
                  const SizedBox(height: 16),
                  _buildAllLessonsList(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _withVideoBackButton(Widget player) {
    return Stack(
      children: [
        player,
        Positioned(
          top: 10,
          right: 10,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white, size: 18),
              tooltip: 'رجوع',
              onPressed: () => Get.back(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerFrame(Widget player) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxHeight = MediaQuery.sizeOf(context).height * 0.52;
        final height = math.min(width * 9 / 16, maxHeight).toDouble();
        final playerWidth = math.min(width, height * 16 / 9).toDouble();
        return Container(
          width: double.infinity,
          height: height,
          color: Colors.black,
          alignment: Alignment.center,
          child: SizedBox(width: playerWidth, height: height, child: player),
        );
      },
    );
  }

  Widget _buildDirectVideoPlayer(VideoPlayerController controller) {
    return _buildPlayerFrame(
      Stack(
        alignment: Alignment.center,
        children: [
          if (controller.value.isInitialized)
            Positioned.fill(child: VideoPlayer(controller))
          else
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black,
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
                ),
              ),
            ),
          if (_videoError != null)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black87,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _videoError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
          if (controller.value.isInitialized && _videoError == null) ...[
            IconButton.filledTonal(
              onPressed: () {
                setState(() {
                  controller.value.isPlaying
                      ? controller.pause()
                      : controller.play();
                });
              },
              iconSize: 34,
              icon: Icon(controller.value.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 8,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFF6C63FF),
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUnavailablePlayer() {
    final link = _currentLesson.videoFile ??
        _currentLesson.lessonLink ??
        _currentLesson.backupLink;
    return _buildPlayerFrame(
      Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.white54, size: 48),
            const SizedBox(height: 10),
            const Text('رابط الدرس غير صالح أو غير متاح',
                style: TextStyle(color: Colors.white70)),
            if (link != null && link.isNotEmpty)
              TextButton(
                onPressed: () => launchUrl(Uri.parse(link)),
                child: const Text('فتح الرابط'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationBar() {
    final hasPrev = _currentIndex > 0;
    final hasNext = _currentIndex < widget.allLessons.length - 1;
    return Row(
      children: [
        Expanded(
          child: _navButton(
            icon: Icons.skip_previous_rounded,
            label: 'السابق',
            enabled: hasPrev,
            onTap: () => _navigateLesson(_currentIndex - 1),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2131),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${_currentIndex + 1} / ${widget.allLessons.length}',
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ),
        Expanded(
          child: _navButton(
            icon: Icons.skip_next_rounded,
            label: 'التالي',
            enabled: hasNext,
            isNext: true,
            onTap: () => _navigateLesson(_currentIndex + 1),
          ),
        ),
      ],
    );
  }

  Widget _navButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
    bool isNext = false,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: enabled
              ? const Color(0xFF6C63FF).withOpacity(0.15)
              : const Color(0xFF1E2131),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: enabled
                ? const Color(0xFF6C63FF).withOpacity(0.4)
                : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!isNext)
              Icon(icon,
                  size: 18,
                  color: enabled ? const Color(0xFF6C63FF) : Colors.white24),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    color: enabled ? const Color(0xFF6C63FF) : Colors.white24,
                    fontSize: 13)),
            const SizedBox(width: 4),
            if (isNext)
              Icon(icon,
                  size: 18,
                  color: enabled ? const Color(0xFF6C63FF) : Colors.white24),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    final youtubeUrl = _currentLesson.youtubeUrl;
    final downloadUrl = _currentLesson.downloadLink?.trim();
    final directVideoUrl = _resolveDirectVideoUrl();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2131),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('معلومات الدرس',
              style: TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 8),
          _infoRow(Icons.play_circle_outline,
              _currentLesson.isYoutube ? 'فيديو YouTube' : 'رابط مباشر'),
          if (youtubeUrl != null ||
              (downloadUrl?.isNotEmpty ?? false) ||
              directVideoUrl != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (youtubeUrl != null)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(youtubeUrl),
                      icon: const Icon(Icons.play_circle_fill_rounded,
                          color: Color(0xFFFF3B30), size: 18),
                      label: const Text('فتح يوتيوب'),
                    ),
                  if (downloadUrl?.isNotEmpty ?? false)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(downloadUrl!),
                      icon: const Icon(Icons.download_rounded,
                          color: Color(0xFF43E97B), size: 18),
                      label: const Text('تحميل الدرس'),
                    ),
                  if (directVideoUrl != null)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(directVideoUrl),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('فتح رابط الفيديو'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openExternalLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      Get.snackbar('الرابط غير صالح', 'تعذر فتح الرابط.');
      return;
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      Get.snackbar('تعذر فتح الرابط', 'تحقق من توفر التطبيق أو المتصفح.');
    }
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.white38),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(color: Colors.white60, fontSize: 13)),
      ],
    );
  }

  Widget _buildAllLessonsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('كل الدروس',
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15)),
        const SizedBox(height: 10),
        ...widget.allLessons.asMap().entries.map((e) {
          final i = e.key;
          final l = e.value;
          final isCurrent = i == _currentIndex;
          return GestureDetector(
            onTap: () => _navigateLesson(i),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isCurrent
                    ? const Color(0xFF6C63FF).withOpacity(0.15)
                    : const Color(0xFF1A1D2E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isCurrent ? const Color(0xFF6C63FF) : Colors.white12,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    l.isWatched
                        ? Icons.check_circle_rounded
                        : isCurrent
                            ? Icons.play_circle_filled_rounded
                            : Icons.play_circle_outline_rounded,
                    color: l.isWatched
                        ? const Color(0xFF43E97B)
                        : isCurrent
                            ? const Color(0xFF6C63FF)
                            : Colors.white38,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${i + 1}. ${l.name}',
                      style: TextStyle(
                        color: isCurrent ? Colors.white : Colors.white70,
                        fontSize: 13,
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
