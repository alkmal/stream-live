import 'dart:async';

import 'package:flu_wake_lock/flu_wake_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iptv/Widget/web_hls_player.dart';
import 'package:iptv/Widget/main_image_widget.dart';
import 'package:iptv/app_material/app_colors.dart';
import 'package:iptv/app_material/app_styles.dart';
import 'package:iptv/database/database_helper.dart';
import 'package:iptv/model/series_details_model.dart';
import 'package:iptv/utils/friendly_routes.dart';
import 'package:iptv/utils/playback_access.dart';
import 'package:iptv/utils/stream_url_builder.dart';

class PlayerScreen extends StatefulWidget {
  final String videoUrl;
  final String title;
  final String? seriesId;
  final bool managePlaybackSession;
  // final String mainTitle;
  final List<Counts>? episodes;

  const PlayerScreen({
    super.key,
    required this.videoUrl,
    required this.title,
    this.seriesId,
    this.managePlaybackSession = true,
    // required this.mainTitle,
    this.episodes,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  String title = '';
  String _webVideoUrl = '';
  String _playbackError = '';
  PlaybackSessionLease? _playbackLease;
  BetterPlayerController? _controller;
  bool _showEpisodes = false;
  int _playbackRequest = 0;
  bool _sessionReplaced = false;
  Timer? timer;
  final FluWakeLock fluWakeLock = FluWakeLock();

  Future<void> enableWakeLock() async {
    if (!kIsWeb) {
      await fluWakeLock.enable();
    }
  }

  // String? currentEpisodeId;

  @override
  void initState() {
    super.initState();
    // fluWakeLock.enable();
    title = widget.title;
    if (!kIsWeb) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) => saveProgress());
    }
    _startPlayback(widget.videoUrl, widget.title, resume: true);
  }

  void _discardController() {
    final controller = _controller;
    _controller = null;
    controller?.dispose(forceDispose: true);
  }

  Future<void> _startPlayback(String url, String newTitle,
      {bool resume = false}) async {
    final request = ++_playbackRequest;
    bool isCurrent() => mounted && request == _playbackRequest;
    _discardController();
    _playbackLease?.dispose();
    _playbackLease = null;
    setState(() {
      title = newTitle;
      _sessionReplaced = false;
      _showEpisodes = false;
      _playbackError = '';
      _webVideoUrl = '';
    });

    final lease =
        widget.managePlaybackSession ? await claimPlaybackSession() : null;
    if (!isCurrent()) {
      lease?.dispose();
      return;
    }
    if (widget.managePlaybackSession && lease == null) {
      setState(() => _playbackError = 'تعذر بدء المشاهدة');
      return;
    }
    _playbackLease = lease;
    lease?.monitor(onReplaced: () {
      if (!isCurrent()) return;
      _playbackRequest++;
      _discardController();
      setState(() {
        _webVideoUrl = '';
        _playbackError = '';
        _showEpisodes = false;
        _sessionReplaced = true;
      });
    });

    final playbackUrl =
        lease == null ? url : playbackUrlWithSession(url, lease.id);
    if (kIsWeb) {
      setState(() => _webVideoUrl = playbackUrl);
      return;
    }

    try {
      final lastPosition =
          resume ? await getLastWatchedPosition(_extractVideoId(url)) : null;
      if (!isCurrent()) return;
      final controller = BetterPlayerController(
        const BetterPlayerConfiguration(
          autoDispose: false,
          autoPlay: false,
          deviceOrientationsAfterFullScreen: [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ],
          deviceOrientationsOnFullScreen: [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ],
          aspectRatio: 16 / 9,
          fit: BoxFit.contain,
          controlsConfiguration: BetterPlayerControlsConfiguration(
            enableSkips: true,
            enableQualities: true,
            enableSubtitles: false,
          ),
        ),
      );
      _controller = controller;
      controller.addEventsListener((event) {
        if (!isCurrent()) return;
        if (event.betterPlayerEventType == BetterPlayerEventType.exception) {
          _handlePlayerError();
        } else if (event.betterPlayerEventType == BetterPlayerEventType.play) {
          unawaited(enableWakeLock());
        }
      });
      setState(() {});
      await controller.setupDataSource(BetterPlayerDataSource(
        BetterPlayerDataSourceType.network,
        playbackUrl,
        liveStream: false,
      ));
      if (!isCurrent()) return;
      await controller.setVolume(1.0);
      if (!isCurrent()) return;
      if (lastPosition != null && lastPosition > 5) {
        await controller.seekTo(Duration(seconds: lastPosition));
        if (!isCurrent()) return;
      }
      await controller.play();
    } catch (_) {
      if (isCurrent()) _handlePlayerError();
    }
  }

  Future<int?> getLastWatchedPosition(String videoId) async {
    if (kIsWeb) return null;
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'watch_progress',
      where: 'content_id = ?',
      whereArgs: [videoId],
    );

    if (result.isNotEmpty) {
      return result.first['watched_duration'] as int;
    } else {
      return null;
    }
  }

  void _playEpisode(String url, String newTitle, {Counts? episode}) async {
    if (kIsWeb) {
      final episodeId = episode?.id?.toString() ?? '';
      if (widget.seriesId != null && episodeId.isNotEmpty) {
        final selectedIndex = widget.episodes?.indexWhere(
              (item) => item.id?.toString() == episodeId,
            ) ??
            0;
        Get.offNamed(
          seriesEpisodeRoute(widget.seriesId, episodeId, newTitle),
          arguments: <String, dynamic>{
            'videoUrl': url,
            'title': newTitle,
            'episodes': widget.episodes ?? <Counts>[],
            'selectedIndex': selectedIndex < 0 ? 0 : selectedIndex,
          },
        );
        return;
      }
    }
    await _startPlayback(url, newTitle);
  }

  String _episodeUrl(Counts episode) {
    final directSource = directPlaybackUrl(episode.directSource);
    if (directSource.isNotEmpty) {
      final sourceUri = Uri.tryParse(directSource);
      if (sourceUri != null && sourceUri.hasScheme) return directSource;
      final playerUri = Uri.tryParse(widget.videoUrl);
      if (playerUri != null && playerUri.hasScheme) {
        if (directSource.startsWith('//')) {
          return '${playerUri.scheme}:$directSource';
        }
        return playerUri.resolveUri(sourceUri ?? Uri()).toString();
      }
      return directSource;
    }

    final id = episode.id?.toString().trim() ?? '';
    if (id.isEmpty) return widget.videoUrl;
    final rawExtension = episode.containerExtension?.toString().trim() ?? '';
    final extension =
        rawExtension.isEmpty ? 'mp4' : rawExtension.replaceFirst('.', '');

    final uri = Uri.tryParse(widget.videoUrl);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      final pathSegments = [...uri.pathSegments];
      if (pathSegments.isNotEmpty) {
        pathSegments[pathSegments.length - 1] = '$id.$extension';
        return uri.replace(pathSegments: pathSegments).toString();
      }
    }
    return widget.videoUrl.replaceAll(
      widget.videoUrl.split('?').first.split('/').last,
      '$id.$extension',
    );
  }

  @override
  void dispose() {
    saveProgress();
    // fluWakeLock.disable();
    timer?.cancel();
    _playbackLease?.dispose();
    _playbackRequest++;
    _discardController();
    super.dispose();
  }

  void _toggleEpisodes() {
    setState(() {
      _showEpisodes = !_showEpisodes;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final screenSize = MediaQuery.of(context).size;
      final panelWidth = screenSize.width < 620
          ? screenSize.width - 24
          : (screenSize.width * .30).clamp(280.0, 380.0).toDouble();
      final hasEpisodes = widget.episodes?.isNotEmpty ?? false;
      return Scaffold(
        backgroundColor: AppColors.blackColor,
        body: Stack(
          children: [
            Positioned.fill(
              child: _webVideoUrl.isEmpty
                  ? const ColoredBox(color: Colors.black)
                  : WebHlsPlayer(
                      key: ValueKey(_webVideoUrl),
                      url: _webVideoUrl,
                      title: title,
                      isLive: false,
                      showMuteFullscreenControls: false,
                    ),
            ),
            if (_sessionReplaced)
              const Positioned.fill(child: PlaybackStoppedNotice())
            else if (_webVideoUrl.isEmpty && _playbackError.isEmpty)
              const Positioned.fill(
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_playbackError.isNotEmpty)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: .82),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _playbackError,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              top: 12,
              start: 12,
              child: SafeArea(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: Colors.black.withValues(alpha: .68),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'رجوع',
                        icon: const Icon(Icons.arrow_back,
                            color: AppColors.whiteColor),
                        onPressed: () {
                          if (Navigator.of(context).canPop()) {
                            Get.back();
                          } else {
                            Get.offAllNamed('/home');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: screenSize.width < 620
                            ? screenSize.width * (hasEpisodes ? .42 : .62)
                            : screenSize.width * .62,
                      ),
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: AppStyles().font18(
                          color: AppColors.whiteColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hasEpisodes)
              PositionedDirectional(
                end: 12,
                top: 12,
                child: Material(
                  color: const Color(0xCC10141C),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _toggleEpisodes,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showEpisodes
                                ? Icons.close_rounded
                                : Icons.video_library_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _showEpisodes
                                ? 'إغلاق الحلقات'
                                : 'الحلقات (${widget.episodes!.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showEpisodes && hasEpisodes)
              Positioned(
                top: 76,
                right: 16,
                bottom: 76,
                width: panelWidth,
                child: Material(
                  color: const Color(0xF2121720),
                  elevation: 18,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                            18, 14, 10, 12),
                        child: Row(
                          children: [
                            const Icon(Icons.video_library_outlined,
                                color: AppColors.subPrimryColor),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'حلقات المسلسل',
                                style: AppStyles().font18(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'إغلاق القائمة',
                              onPressed: _toggleEpisodes,
                              icon: const Icon(Icons.close_rounded,
                                  color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: Colors.white24),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.all(10),
                          itemCount: widget.episodes!.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final episode = widget.episodes![index];
                            final episodeTitle = episode.title
                                        ?.toString()
                                        .trim()
                                        .isNotEmpty ==
                                    true
                                ? episode.title.toString()
                                : 'الحلقة ${episode.episodeNum ?? index + 1}';
                            final isCurrent = title == episodeTitle;
                            return Material(
                              color: isCurrent
                                  ? AppColors.primryColor.withValues(alpha: .28)
                                  : Colors.white.withValues(alpha: .06),
                              borderRadius: BorderRadius.circular(12),
                              child: ListTile(
                                dense: true,
                                contentPadding:
                                    const EdgeInsetsDirectional.fromSTEB(
                                        10, 2, 14, 2),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: isCurrent
                                      ? AppColors.primryColor
                                      : Colors.white12,
                                  child: Icon(
                                    isCurrent
                                        ? Icons.equalizer_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  episodeTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: isCurrent
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                ),
                                onTap: () => _playEpisode(
                                  _episodeUrl(episode),
                                  episodeTitle,
                                  episode: episode,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onDoubleTap: _toggleEpisodes,
        child: Stack(
          children: [
            if (_sessionReplaced)
              const Positioned.fill(child: PlaybackStoppedNotice())
            else
              Center(
                child: _controller == null
                    ? const CircularProgressIndicator()
                    : AspectRatio(
                        aspectRatio: 16 / 9,
                        child: BetterPlayer(
                            key: ObjectKey(_controller),
                            controller: _controller!),
                      ),
              ),
            if (_playbackError.isNotEmpty)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: .82),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _playbackError,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              top: 12,
              start: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: .68),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'رجوع',
                      icon: const Icon(Icons.arrow_back,
                          color: AppColors.whiteColor),
                      onPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Get.back();
                        } else {
                          Get.offAllNamed('/home');
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.58,
                    ),
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.episodes != null && widget.episodes!.isNotEmpty)
              PositionedDirectional(
                top: 12,
                end: 12,
                child: Material(
                  color: const Color(0xCC10141C),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _toggleEpisodes,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showEpisodes
                                ? Icons.close_rounded
                                : Icons.video_library_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text('الحلقات',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showEpisodes &&
                widget.episodes != null &&
                widget.episodes!.isNotEmpty)
              Positioned(
                top: 25,
                bottom: 20,
                right: 10,
                child: Container(
                  width: 250,
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
                  decoration: BoxDecoration(
                    color: AppColors.greysub4Color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      // زر الإغلاق
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 16.0),
                            child: Text('الحلقات',
                                textAlign: TextAlign.center,
                                style: AppStyles().font20(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.blackColor,
                                )),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close,
                                color: AppColors.blackColor),
                            onPressed: _toggleEpisodes,
                          ),
                        ],
                      ),
                      // القائمة
                      Expanded(
                        child: ListView.builder(
                          itemCount: widget.episodes!.length,
                          itemBuilder: (context, index) {
                            final ep = widget.episodes![index];
                            final isCurrent = title == ep.title;

                            return Card(
                              color: isCurrent ? AppColors.primryColor : null,
                              child: ListTile(
                                leading: Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: MainImageWidget(
                                    image: ep.info?.movieImage,
                                    radius: 5,
                                  ),
                                ),
                                title: Text(
                                  ep.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: isCurrent
                                        ? AppColors.whiteColor
                                        : AppColors.blackColor,
                                  ),
                                ),
                                onTap: () {
                                  _playEpisode(_episodeUrl(ep),
                                      ep.title?.toString() ?? '',
                                      episode: ep);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              )
          ],
        ),
      ),
    );
  }

  void saveProgress() async {
    if (kIsWeb || _controller?.videoPlayerController == null) return;
    final position = _controller?.videoPlayerController!.value.position;
    final duration = _controller?.videoPlayerController!.value.duration;

    if (duration != null) {
      final watchedSeconds = position!.inSeconds;
      final totalSeconds = duration.inSeconds;

      if (watchedSeconds > totalSeconds / 2 && totalSeconds > 0) {
        final videoContentId =
            _extractVideoId(_controller!.betterPlayerDataSource!.url);

        await DatabaseHelper.instance.saveProgress(
          videoContentId,
          widget.episodes != null ? 'series' : 'movie',
          null, // ممكن تمرر رقم الحلقة
          watchedSeconds,
          totalSeconds,
        );
      }
    }
  }

  String _extractVideoId(String url) {
    // التعبير العادي لاستخراج المعرف الذي يأتي قبل أي امتداد (مثل .mp4 أو .avi أو .mkv)
    final regex =
        RegExp(r'\/([^\/]+)\.[a-zA-Z0-9]+$'); // يبحث عن أي جزء قبل الامتداد
    final match = regex.firstMatch(url);

    if (match != null) {
      return match.group(1) ?? ""; // إرجاع المعرف
    } else {
      return ""; // في حال لم يتم العثور على المعرف
    }
  }

  void _handlePlayerError() {
    if (!mounted || _sessionReplaced || _playbackError.isNotEmpty) return;
    setState(() =>
        _playbackError = 'تعذّر تشغيل الفيديو. تحقّق من الاتصال ثم أعد فتحه.');
  }
}
