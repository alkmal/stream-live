import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:flu_wake_lock/flu_wake_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iptv/Widget/main_image_widget.dart';
import 'package:iptv/Widget/web_hls_player.dart';
import 'package:iptv/api/api_helper.dart';
import 'package:iptv/app_material/app_colors.dart';
import 'package:iptv/app_material/app_styles.dart';
import 'package:iptv/controller/home_getx_controller.dart';
import 'package:iptv/model/stream_model.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/utils/app_helper.dart';
import 'package:iptv/utils/circal_animated.dart';
import 'package:iptv/utils/friendly_routes.dart';
import 'package:iptv/utils/playback_access.dart';
import 'package:iptv/utils/share_content.dart';
import 'package:iptv/utils/stream_url_builder.dart';

class LiveScreen extends StatefulWidget {
  final String? url;
  final String? name;
  const LiveScreen({
    super.key,
    this.url,
    this.name,
  });

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with AppHelper, ApiHelper {
  late final HomeGetxController homeGetxController;
  BetterPlayerController? _betterPlayerController;
  // late BetterPlayerConfiguration betterPlayerConfig;

  int _focusedIndex = 0;
  bool _sessionReplaced = false;

  String _errorText = '';
  String _retryMessage = '';
  // bool _isLoading = false;
  bool _showMenu = true;
  bool _hasInitializedWebMenu = false;
  bool _showFocusIndex = false;
  bool _showPlayPauseArrow = false;
  Timer? _hideControlsTimer;
  final FluWakeLock fluWakeLock = FluWakeLock();
  String? _webStreamUrl;
  String? _webStreamName;
  PlaybackSessionLease? _playbackLease;
  int _playbackRequestId = 0;
  bool _initialPlaybackRequested = false;

  Future<void> enableWakeLock() async {
    if (!kIsWeb) {
      await fluWakeLock.enable();
    }
  }

  @override
  void initState() {
    super.initState();
    homeGetxController = Get.isRegistered<HomeGetxController>()
        ? Get.find<HomeGetxController>()
        : Get.put(HomeGetxController());
    // fluWakeLock.enable();
    _webStreamName = widget.name ?? SharedPrefController().streamName;
    final initialUrl = widget.url ?? SharedPrefController().lastUrl;
    if (initialUrl?.trim().isNotEmpty == true) _initialPlaybackRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (initialUrl?.trim().isNotEmpty == true) {
        _playStream(initialUrl!, _webStreamName ?? 'بث مباشر');
      }
      if (kIsWeb) _ensureWebListLoaded();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kIsWeb && !_hasInitializedWebMenu) {
      _showMenu = MediaQuery.sizeOf(context).width >= 700;
      _hasInitializedWebMenu = true;
    }
  }

  Future<void> _ensureWebListLoaded() async {
    if (!mounted) return;
    if (homeGetxController.categories.isEmpty) {
      await homeGetxController.getCategories();
    }
    if (homeGetxController.streams.isEmpty) {
      await homeGetxController.getStreams();
    }

    homeGetxController.filterStreams();
    final hasCategoryForStream = homeGetxController.streams.any((stream) =>
        homeGetxController.categories.any(
            (category) => category.categoryId == stream.categoryId));
    if (homeGetxController.streams.isNotEmpty && !hasCategoryForStream) {
      // A browser can retain an old SQLite catalog whose category IDs no
      // longer match its cached streams. Reload both sides together so the
      // live list does not stay blank even though the server has channels.
      await _refreshWebChannelCatalog(clearCache: true);
    }

    if (!_initialPlaybackRequested &&
        (_webStreamUrl == null || _webStreamUrl!.isEmpty) &&
        homeGetxController.streamsFilterd.isNotEmpty) {
      _initialPlaybackRequested = true;
      final firstStream = homeGetxController.streamsFilterd.first;
      homeGetxController.changeSelectedStreamName(firstStream.name ?? '');
      final url = streamPlaybackUrl(firstStream);
      _playStream(url, firstStream.name ?? '', stream: firstStream);
    }
  }

  Future<void> _refreshWebChannelCatalog({bool clearCache = false}) async {
    await homeGetxController.getCategories(clearData: clearCache);
    await homeGetxController.getStreams(clearData: clearCache);
    homeGetxController.filterStreams();
  }

  // void _initializeWakeLock() {
  //   if (!kIsWeb) {
  //     _fluWakeLock.enable();
  //   }
  // }

  // void _initializeBetterPlayer() {
  //   _betterPlayerConfig = BetterPlayerConfiguration(
  //     aspectRatio: 16 / 9,
  //     fit: BoxFit.fill,
  //     autoPlay: true,
  //     controlsConfiguration: BetterPlayerControlsConfiguration(
  //       showControls: false, // Hide default controls
  //       enableSkips: false,
  //       enablePlayPause: false,
  //     ),
  //   );
  //   _betterPlayerController = BetterPlayerController(_betterPlayerConfig);
  // }

  // void _setupBetterPlayerListeners() {
  //   _betterPlayerController.addEventsListener((event) {
  //     if (event.betterPlayerEventType == BetterPlayerEventType.exception) {
  //       _handlePlaybackError('An error occurred: $event');
  //     } else if (event.betterPlayerEventType ==
  //         BetterPlayerEventType.initialized) {
  //       if (_isLoading) {
  //         setState(() {
  //           _isLoading = false;
  //           _errorText = '';
  //           _retryCount = 0;
  //         });
  //       }
  //     } else if (event.betterPlayerEventType ==
  //         BetterPlayerEventType.bufferingStart) {
  //       if (!_isLoading) {
  //         setState(() {
  //           _isLoading = true;
  //           _errorText = '';
  //         });
  //       }
  //     } else if (event.betterPlayerEventType == BetterPlayerEventType.play) {
  //       if (_isLoading) {
  //         setState(() {
  //           _isLoading = false;
  //           _errorText = '';
  //           _retryCount = 0;
  //         });
  //       }
  //     } else if (event.betterPlayerEventType ==
  //         BetterPlayerEventType.finished) {
  //       _handlePlaybackError('Playback completed, retrying...');
  //     } else if (event.betterPlayerEventType ==
  //         BetterPlayerEventType.exception) {
  //       _handlePlaybackError('Playback failed, retrying in 5 seconds...');
  //     }
  //   });
  // }

  // void loadInitialStream() {
  //   final String? initialUrl = widget.url ?? SharedPrefController().lastUrl;
  //   final String? initialName =
  //       widget.name ?? SharedPrefController().streamName;

  //   print('=============$initialUrl');

  //   if (initialUrl != null &&
  //       initialUrl.isNotEmpty &&
  //       initialName != null &&
  //       initialName.isNotEmpty) {
  //     _playStream(initialUrl, initialName);
  //   } else if (SharedPrefController().lastUrl != null &&
  //       SharedPrefController().streamName != null) {
  //     _playStream(
  //         SharedPrefController().lastUrl!, SharedPrefController().streamName!);
  //   }
  // }

  @override
  void dispose() {
    // restore system UI when leaving live screen
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
          overlays: [SystemUiOverlay.bottom]);
    }
    _betterPlayerController?.dispose();
    _playbackLease?.dispose();
    _playbackRequestId++;
    _hideControlsTimer?.cancel();
    if (!kIsWeb) {
      // fluWakeLock.disable();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    enableWakeLock();

    final screenWidth = MediaQuery.of(context).size.width;
    final webPlayerActive =
        kIsWeb && _webStreamUrl != null && _webStreamUrl!.isNotEmpty;

    return Scaffold(
      body: KeyboardListener(
        focusNode: FocusNode(),
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: [
            InkWell(
              onTap: _toggleControlsVisibility,
              onDoubleTap: () {
                setState(() {
                  _showMenu = !_showMenu;
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_sessionReplaced)
                    const Positioned.fill(child: PlaybackStoppedNotice())
                  else if (webPlayerActive)
                    WebHlsPlayer(
                      key: ValueKey(_webStreamUrl),
                      url: _webStreamUrl!,
                      title: _webStreamName ?? 'Stream Live',
                      isLive: true,
                    )
                  else if (_betterPlayerController != null)
                    BetterPlayer(
                      controller: _betterPlayerController!,
                    )
                  else
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const AnimatedCircle(),
                          const SizedBox(height: 10),
                          Obx(
                            () => Visibility(
                              visible: homeGetxController.isLoadingStream.value,
                              child: Text(
                                'جاري جلب قائمة التشغيل ...',
                                style: AppStyles().font16(
                                  color: AppColors.primryColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (!_sessionReplaced && _errorText.isNotEmpty)
                    Center(
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                            color: AppColors.blacksub3Color,
                            borderRadius: BorderRadius.circular(16)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Center(
                              child: Text(
                                _errorText,
                                style: AppStyles().font12(
                                  color: AppColors.whiteColor,
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (_retryMessage.isNotEmpty)
                              Center(
                                child: Text(
                                  _retryMessage,
                                  style: AppStyles().font12(
                                    color: AppColors.whiteColor,
                                    // fontWeight: FontColors.w300,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                            if (_retryMessage.isNotEmpty)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextButton(
                                    onPressed: () async {
                                      setState(() {
                                        SharedPrefController()
                                            .updateLastUrl(lastUrl: '');
                                        _errorText = '';
                                        _retryMessage = '';
                                      });
                                      if (homeGetxController
                                              .isLoadingMovieStream.value ||
                                          homeGetxController
                                              .isLoadingSeriesStream.value) {
                                        return;
                                      }
                                      await _refreshWebChannelCatalog(
                                          clearCache: true);
                                    },
                                    child: Text(
                                      'تحديث القنوات',
                                      style: AppStyles().font12(
                                        color: AppColors.primryColor,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  TextButton(
                                    onPressed: () => contactDialog(),
                                    child: Text(
                                      'تواصل معنا للاشتراك',
                                      style: AppStyles().font12(
                                        color: AppColors.greenColor,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Visibility(
              visible: _showMenu,
              replacement: Align(
                alignment: AlignmentDirectional.topStart,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: CircleAvatar(
                      backgroundColor: AppColors.whiteColor,
                      child: IconButton(
                        tooltip: 'فتح قائمة القنوات',
                        icon: const Icon(
                          Icons.list,
                          color: Colors.black,
                        ),
                        onPressed: () {
                          setState(() {
                            _showMenu = true;
                          });
                        },
                      ),
                    ),
                  ),
                ),
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      height: Get.height,
                      width: (screenWidth * 0.25).clamp(220.0, 360.0),
                      decoration: BoxDecoration(
                        color: AppColors.primryColor.withAlpha(160),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                10, 8, 4, 0),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'إغلاق قائمة القنوات',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    setState(() {
                                      _showMenu = false;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close,
                                    color: AppColors.whiteColor,
                                    size: 20,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'قنوات البث',
                                    style: AppStyles().font14(
                                      color: AppColors.whiteColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: IconButton(
                                  onPressed: () {
                                    if (homeGetxController.categoryIndex.value >
                                        0) {
                                      homeGetxController.categoryIndex.value--;
                                    } else {
                                      homeGetxController.categoryIndex.value =
                                          homeGetxController.categories.length -
                                              1;
                                    }
                                    homeGetxController.filterStreams();
                                  },
                                  icon: const Icon(
                                    Icons.arrow_back_ios,
                                    color: AppColors.whiteColor,
                                    size: 15,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Obx(() {
                                    if (homeGetxController
                                        .isLoadingCategory.value) {
                                      return const Text('');
                                    } else if (homeGetxController
                                        .categories.isNotEmpty) {
                                      // show current category and allow picking
                                      return InkWell(
                                        onTap: () {
                                          Get.defaultDialog(
                                            title: 'التصنيفات',
                                            content: SizedBox(
                                              height: Get.height * 0.5,
                                              child: ListWheelScrollView(
                                                itemExtent: 35,
                                                children: List.generate(
                                                  homeGetxController
                                                      .categories.length,
                                                  (index) => InkWell(
                                                    onTap: () {
                                                      homeGetxController
                                                          .categoryIndex
                                                          .value = index;
                                                      homeGetxController
                                                          .filterStreams();
                                                      Get.back();
                                                    },
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                              5),
                                                      child: Text(
                                                        homeGetxController
                                                                .categories[
                                                                    index]
                                                                .categoryName ??
                                                            '',
                                                        style: AppStyles().font16(
                                                            color: homeGetxController
                                                                        .categoryIndex
                                                                        .value ==
                                                                    index
                                                                ? AppColors
                                                                    .primryColor
                                                                : AppColors
                                                                    .blackColor),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                        child: Text(
                                          homeGetxController
                                                  .categories[homeGetxController
                                                      .categoryIndex.value]
                                                  .categoryName ??
                                              '',
                                          style: AppStyles().font12(
                                            color: AppColors.whiteColor,
                                            fontWeight: FontWeight.w300,
                                          ),
                                        ),
                                      );
                                    } else {
                                      return Text('',
                                          style: AppStyles().font12(
                                            color: AppColors.whiteColor,
                                            fontWeight: FontWeight.w300,
                                          ));
                                    }
                                  }),
                                ),
                              ),
                              Expanded(
                                child: IconButton(
                                  onPressed: () {
                                    if (homeGetxController.categoryIndex.value <
                                        homeGetxController.categories.length -
                                            1) {
                                      homeGetxController.categoryIndex.value++;
                                    } else {
                                      homeGetxController.categoryIndex.value =
                                          0;
                                    }
                                    homeGetxController.filterStreams();
                                  },
                                  icon: const Icon(
                                    Icons.arrow_forward_ios,
                                    size: 15,
                                    color: AppColors.whiteColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          Expanded(
                            child: Obx(() {
                              if (homeGetxController.isLoadingStream.value) {
                                return const Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.whiteColor,
                                  ),
                                );
                              } else if (homeGetxController
                                  .streamsFilterd.isNotEmpty) {
                                return ListView.separated(
                                  separatorBuilder: (context, index) {
                                    return const Divider();
                                  },
                                  shrinkWrap: true,
                                  itemCount:
                                      homeGetxController.streamsFilterd.length,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 3),
                                  itemBuilder: (context, index) {
                                    return Container(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: homeGetxController
                                                      .streamsFilterd[index]
                                                      .name !=
                                                  homeGetxController
                                                      .selectedStreamName.value
                                              ? 8
                                              : 3),
                                      decoration: BoxDecoration(
                                          color: homeGetxController
                                                      .streamsFilterd[index]
                                                      .name ==
                                                  homeGetxController
                                                      .selectedStreamName.value
                                              ? AppColors.primryColor
                                                  .withAlpha(150)
                                              : _showFocusIndex &&
                                                      _focusedIndex == index
                                                  ? AppColors.primryColor
                                                      .withAlpha(100)
                                                  : null,
                                          borderRadius:
                                              BorderRadius.circular(4)),
                                      child: InkWell(
                                        focusColor: AppColors.primryColor
                                            .withAlpha(100),
                                        onFocusChange: (value) {
                                          if (value) {
                                            setState(() {
                                              _focusedIndex = index;
                                            });
                                          }
                                        },
                                        onTap: () async {
                                          final selectedStream =
                                              homeGetxController
                                                  .streamsFilterd[index];
                                          if (kIsWeb &&
                                              selectedStream.streamId != null) {
                                            Get.offNamed(
                                              liveRoute(selectedStream),
                                              arguments: selectedStream,
                                            );
                                            return;
                                          }

                                          setState(() {
                                            _errorText = '';
                                            _retryMessage = '';
                                            if (kIsWeb &&
                                                MediaQuery.sizeOf(context)
                                                        .width <
                                                    700) {
                                              _showMenu = false;
                                            }
                                          });

                                          homeGetxController
                                              .changeSelectedStreamName(
                                                  selectedStream.name ?? '');
                                          final String url =
                                              _buildStreamUrl(index: index);
                                          _playStream(
                                              url, selectedStream.name ?? '',
                                              stream: selectedStream);
                                        },
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  (index + 1).toString(),
                                                  style: AppStyles().font12(
                                                    color: AppColors.whiteColor,
                                                    fontWeight: FontWeight.w300,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                _buildStreamIcon(
                                                    homeGetxController
                                                        .streamsFilterd[index]
                                                        .streamIcon),
                                              ],
                                            ),
                                            SizedBox(
                                              width: 142,
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      homeGetxController
                                                              .streamsFilterd[
                                                                  index]
                                                              .name ??
                                                          'Name',
                                                      textAlign: TextAlign.end,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppStyles().font12(
                                                        color: AppColors
                                                            .whiteColor,
                                                        fontWeight: homeGetxController
                                                                    .selectedStreamName
                                                                    .value ==
                                                                homeGetxController
                                                                    .streamsFilterd[
                                                                        index]
                                                                    .name
                                                            ? FontWeight.w400
                                                            : FontWeight.w300,
                                                      ),
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip: 'مشاركة القناة',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    color: AppColors.whiteColor,
                                                    iconSize: 18,
                                                    onPressed: homeGetxController
                                                                .streamsFilterd[
                                                                    index]
                                                                .streamId ==
                                                            null
                                                        ? null
                                                        : () {
                                                            final stream =
                                                                homeGetxController
                                                                        .streamsFilterd[
                                                                    index];
                                                            shareAppRoute(
                                                              route: liveRoute(
                                                                  stream),
                                                              title:
                                                                  stream.name ??
                                                                      'قناة',
                                                              context: context,
                                                            );
                                                          },
                                                    icon: const Icon(
                                                        Icons.share_rounded),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              } else {
                                return Expanded(
                                  child: Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text('لا يوجد قنوات',
                                            style: AppStyles().font12(
                                              color: AppColors.whiteColor,
                                              fontWeight: FontWeight.w300,
                                            )),
                                        const SizedBox(height: 10),
                                        TextButton(
                                          onPressed: () async {
                                            await _refreshWebChannelCatalog(
                                                clearCache: true);
                                          },
                                          child: Text(
                                            'تحديث',
                                            style: AppStyles().font12(
                                              color: AppColors.whiteColor,
                                              fontWeight: FontWeight.w300,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PositionedDirectional(
              top: 12,
              end: 12,
              child: SafeArea(
                child: CircleAvatar(
                  backgroundColor: Colors.black.withValues(alpha: .68),
                  child: IconButton(
                    tooltip: 'رجوع',
                    icon: const Icon(
                      Icons.arrow_back,
                      color: AppColors.whiteColor,
                    ),
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Get.back();
                      } else {
                        Get.offAllNamed('/home');
                      }
                    },
                  ),
                ),
              ),
            ),

            // if (_showPlayPauseArrow)
            //   Center(
            //     child: IconButton(
            //       onPressed: _togglePlayPause,
            //       icon: Icon(
            //         _betterPlayerController.isPlaying() == true
            //             ? Icons.pause_circle_outline_outlined
            //             : Icons.play_circle_outline,
            //         color: AppColors.whiteColor,
            //         size: 100,
            //       ),
            //     ),
            //   ),
            // if (_showPlayPauseArrow)
            //   Align(
            //     alignment: AlignmentDirectional.topEnd,
            //     child: Padding(
            //       padding: const EdgeInsets.all(10.0),
            //       child: InkWell(
            //         onTap: () {
            //           _isRetrying = false;
            //           setState(() {
            //             _errorText = '';
            //             _retryCount = 0;
            //             _retryMessage = '';
            //           });
            //           _playStream(SharedPrefController().lastUrl!,
            //               SharedPrefController().streamName!);
            //         },
            //         child: Container(
            //           padding: const EdgeInsets.all(10.0),
            //           decoration: BoxDecoration(
            //             color: AppColors.whiteColor,
            //             borderRadius: BorderRadius.circular(50),
            //           ),
            //           child: const Row(
            //             mainAxisSize: MainAxisSize.min,
            //             children: [
            //               CircleAvatar(
            //                 radius: 5,
            //                 backgroundColor: AppColors.redColor,
            //               ),
            //               SizedBox(width: 5),
            //               Text('مباشر'),
            //             ],
            //           ),
            //         ),
            //       ),
            //     ),
            //   ),
          ],
        ),
      ),
    );
  }

  Widget _buildStreamIcon(String? iconUrl) {
    return MainImageWidget(
      image: iconUrl,
      height: 40,
      width: 40,
      fit: BoxFit.fitWidth,
    );
  }

  String _buildStreamUrl({required int index}) {
    final stream = homeGetxController.streamsFilterd[index];
    // IPTV live endpoints expose a continuous TS response. Let mpegts.js read
    // that response directly instead of wrapping it in a synthetic HLS playlist.
    return streamPlaybackUrl(stream);
  }

  void _playStream(String url, String name, {StreamModel? stream}) async {
    _initialPlaybackRequested = true;
    final requestId = ++_playbackRequestId;
    bool isCurrent() => mounted && _playbackRequestId == requestId;
    final playbackSource = normalizeLivePlaybackUrl(url);
    final canPlay = await ensurePlaybackAccess(
      type: 'live',
      url: playbackSource,
      title: name,
      contentId: stream?.streamId,
      extension: 'ts',
      directSource: stream?.directSource,
    );
    if (!canPlay) {
      return;
    }
    if (!isCurrent()) return;

    _playbackLease?.dispose();
    _playbackLease = null;
    await _betterPlayerController?.pause();
    if (!isCurrent()) return;
    setState(() => _sessionReplaced = false);
    final lease = await claimPlaybackSession();
    if (!mounted || requestId != _playbackRequestId) {
      lease?.dispose();
      return;
    }
    if (lease == null) {
      setState(() {
        _errorText = 'تعذر بدء المشاهدة';
        _retryMessage = '';
        _webStreamUrl = null;
      });
      return;
    }
    final playbackUrl = playbackUrlWithSession(playbackSource, lease.id);
    _playbackLease = lease;
    lease.monitor(onReplaced: () {
      if (!isCurrent()) return;
      _playbackRequestId++;
      _betterPlayerController?.dispose();
      _betterPlayerController = null;
      setState(() {
        _sessionReplaced = true;
        _webStreamUrl = null;
        _showMenu = false;
        _errorText = '';
        _retryMessage = '';
      });
    });

    setState(() {
      // _isLoading = true;
      _errorText = '';
      _retryMessage = '';
    });

    if (kIsWeb) {
      SharedPrefController().updateLastUrl(lastUrl: playbackSource);
      SharedPrefController().updateStreamName(streamName: name);
      setState(() {
        _webStreamUrl = playbackUrl;
        _webStreamName = name;
      });
      return;
    }

    final source = BetterPlayerDataSource(
      BetterPlayerDataSourceType.network,
      playbackUrl,
      liveStream: true,
      notificationConfiguration: BetterPlayerNotificationConfiguration(
        showNotification: true,
        title: name,
        author: "Stream Live",
      ),
    );

    // Reconnect using the same lease. Only a viewer's new channel selection
    // may claim the account from another device.
    for (var attempt = 1; isCurrent(); attempt++) {
      try {
        final controller = _betterPlayerController ??= BetterPlayerController(
          const BetterPlayerConfiguration(
            deviceOrientationsAfterFullScreen: [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight
            ],
            deviceOrientationsOnFullScreen: [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight
            ],
            aspectRatio: 16 / 9,
            autoPlay: false,
            looping: false,
            handleLifecycle: true,
            allowedScreenSleep: false,
            fit: BoxFit.contain,
          ),
        );
        await controller.setupDataSource(source);
        if (!isCurrent()) return;
        await controller.setVolume(1.0);
        if (!isCurrent()) return;
        await controller.play();
        if (!isCurrent()) return;
        SharedPrefController().updateLastUrl(lastUrl: playbackSource);
        SharedPrefController().updateStreamName(streamName: name);
        SharedPrefController().updateSelectedCategoryIndex(
          selectedCategoryIndex: homeGetxController.categoryIndex.value,
        );
        setState(() => _errorText = '');
        return;
      } catch (_) {
        if (!isCurrent()) return;
        if (attempt == 3) {
          setState(() {
            _errorText = 'تعذّر تشغيل القناة';
            _retryMessage = 'تحقّق من الاتصال أو اختر قناة أخرى.';
          });
          return;
        }
        setState(() => _errorText = 'جارٍ إعادة الاتصال بالقناة…');
        await Future.delayed(const Duration(seconds: 5));
      }
    }
  }

  void _toggleControlsVisibility() {
    setState(() {
      _showPlayPauseArrow = !_showPlayPauseArrow;
    });

    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 5), () {
      if (_showPlayPauseArrow) {
        setState(() {
          _showPlayPauseArrow = false;
        });
      }
    });
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.select) {
        setState(() {
          _showMenu = !_showMenu;
        });
        if (homeGetxController.streamsFilterd.isNotEmpty) {
          homeGetxController.changeSelectedStreamName(
              homeGetxController.streamsFilterd[_focusedIndex].name ?? '');
          final String url = _buildStreamUrl(index: _focusedIndex);
          _playStream(
            url,
            homeGetxController.streamsFilterd[_focusedIndex].name ?? '',
            stream: homeGetxController.streamsFilterd[_focusedIndex],
          );
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        if (!_showFocusIndex) {
          setState(() {
            _showFocusIndex = true;
          });
        }
        if (!_showMenu && _focusedIndex > 0) {
          _focusedIndex--;
          homeGetxController.changeSelectedStreamName(
              homeGetxController.streamsFilterd[_focusedIndex].name ?? '');
          final String url = _buildStreamUrl(index: _focusedIndex);
          _playStream(
            url,
            homeGetxController.streamsFilterd[_focusedIndex].name ?? '',
            stream: homeGetxController.streamsFilterd[_focusedIndex],
          );
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        if (!_showFocusIndex) {
          setState(() {
            _showFocusIndex = true;
          });
        }
        if (!_showMenu &&
            _focusedIndex < homeGetxController.streamsFilterd.length - 1) {
          _focusedIndex++;
          homeGetxController.changeSelectedStreamName(
              homeGetxController.streamsFilterd[_focusedIndex].name ?? '');
          final String url = _buildStreamUrl(index: _focusedIndex);
          _playStream(
            url,
            homeGetxController.streamsFilterd[_focusedIndex].name ?? '',
            stream: homeGetxController.streamsFilterd[_focusedIndex],
          );
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        if (!_showMenu) {
          setState(() {
            _showMenu = true;
          });
        }
        if (homeGetxController.categoryIndex.value <
            homeGetxController.categories.length - 1) {
          homeGetxController.categoryIndex.value++;
        } else {
          homeGetxController.categoryIndex.value = 0;
        }
        homeGetxController.filterStreams();
      } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        if (!_showMenu) {
          setState(() {
            _showMenu = true;
          });
        }
        if (homeGetxController.categoryIndex.value > 0) {
          homeGetxController.categoryIndex.value--;
        } else {
          homeGetxController.categoryIndex.value =
              homeGetxController.categories.length - 1;
        }
        homeGetxController.filterStreams();
      }
    }
  }
}
