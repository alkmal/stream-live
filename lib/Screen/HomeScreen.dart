import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flu_wake_lock/flu_wake_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iptv/Screen/SplashScreen.dart';
import 'package:iptv/Screen/Widget/appBarrWidget.dart';
import 'package:iptv/api/api_controller/api_controller.dart';
import 'package:iptv/api/api_helper.dart';
import 'package:iptv/app_material/app_styles.dart';
import 'package:iptv/controller/download_getx_controller.dart';
// import 'package:iptv/controller/download_getx_controller.dart';
import 'package:iptv/controller/fb_notifications_controller.dart';
import 'package:iptv/controller/home_getx_controller.dart';
import 'package:iptv/database/database_helper.dart';
import 'package:iptv/model/contact_model.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';
import 'package:iptv/utils/app_helper.dart';
import 'package:permission_handler/permission_handler.dart';

ContactModel? contactModel;

class HomeScreen extends StatefulWidget {
  final bool forceUpdate;
  const HomeScreen({super.key, this.forceUpdate = false});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with ApiHelper, AppHelper, FBNotificationsController {
  HomeGetxController homeGetxController = Get.put(HomeGetxController());

  DownloadGetxController? downloadGetxController =
      kIsWeb ? null : Get.put(DownloadGetxController());
  TextEditingController searchController = TextEditingController();

  String errorText = '';
  bool isLoading = false;
  bool showDetails = false;
  bool showSearch = false;
  bool expandedVideo = false;
  bool isDialogOpen = false; // متغير لتتبع حالة الحوار المفتوح
  int selectedType = 0;
  bool isLiveFocused = false; // متغير لتتبع حالة الحوار المفتوح
  bool isMovieFocused = false; // متغير لتتبع حالة الحوار المفتوح
  bool isSeriesFocused = false; // متغير لتتبع حالة الحوار المفتوح

  // bool _isPlayerBusy = false;

  int? streamId;

  void permission() async {
    if (!await Permission.notification.isGranted) {
      await Permission.notification.request();
    }
  }

  void fcmToken() async {
    if (kIsWeb) return;
    // String? fcm =
    await FirebaseMessaging.instance.getToken();
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      requestNotificationPermissions();
      initializeForegroundNotificationForAndroid();
      mangeNotificationAction();
      fcmToken();
      permission();
    }

    searchController = TextEditingController();
    if (SharedPrefController().deviceId == null) {
      SharedPrefController().updateDeviceId(deviceId: generateRandomString());
    }
    if (SharedPrefController().name.isEmpty) {
      SharedPrefController().clear();
      if (!kIsWeb) {
        DatabaseHelper.instance.clearDatabase();
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          Get.offAll(() => const SplashScreen());
          showMeesage(
            title: 'انتهت الجلسة',
            // subTitle: 'تم انتهاء الجلسة الخاصة بك',
            isError: true,
          );
        } catch (_) {}
      });

      return;
    }
    getContact();
    getProfile();
    getStreams();

    final savedStreamName = SharedPrefController().streamName;
    if (SharedPrefController().lastUrl != null && savedStreamName != null) {
      // controller.setDataSource(
      //   '${SharedPrefController().lastUrl}$stringHeader',
      //   autoPlay: true,
      // );
      homeGetxController.changeSelectedStreamName(savedStreamName);
      homeGetxController.changeSelectedCategoryIndex(
          SharedPrefController().selectedCategoryIndex);
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    // controller.dispose();
    super.dispose();
  }

  void getProfile() async {
    await ApiController().checkProfile();
    if (SharedPrefController().name.isEmpty) {
      SharedPrefController().clear();
      if (!kIsWeb) {
        DatabaseHelper.instance.clearDatabase();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          Get.offAll(() => const SplashScreen());
          showMeesage(
            title: 'انتهت الجلسة',
            // subTitle: 'تم انتهاء الجلسة الخاصة بك',
            isError: true,
          );
        } catch (_) {}
      });
    } else {
      if (SharedPrefController().status != 'Active') {
        contactDialog(
          // settings: contactModel!,
          actice: false,
        );
      }
    }
  }

  void getStreams() async {
    if (widget.forceUpdate) {
      forceUpdateDialog();
      await DatabaseHelper.instance.clearWatchProgress();
    }
    final dbHelper = DatabaseHelper.instance;
    final freeCat = await dbHelper.getCategory("free_channels");
    bool mustRefresh = (freeCat == null);

    // يجب الانتظار لاكتمال جلب الفئات أولاً قبل القنوات
    // لضمان وجود free_channels في قاعدة البيانات المحلية
    await homeGetxController.getCategories(
        clearData: widget.forceUpdate || mustRefresh);
    await homeGetxController.getStreams(
        clearData: widget.forceUpdate || mustRefresh);
    await homeGetxController.getMovieCategories(clearData: widget.forceUpdate);
    await homeGetxController.getMovieStreams(clearData: widget.forceUpdate);
    await homeGetxController.getSeriesCategories(clearData: widget.forceUpdate);
    await homeGetxController.getSeriesStreams(clearData: widget.forceUpdate);
  }

  final FluWakeLock fluWakeLock = FluWakeLock();

  void enableWakeLock() {
    if (!kIsWeb) {
      fluWakeLock.enable();
    }
  }

  @override
  Widget build(BuildContext context) {
    enableWakeLock();

    final screenWidth = MediaQuery.of(context).size.width;
    final isPortrait = screenWidth < 700 ||
        MediaQuery.of(context).orientation == Orientation.portrait;

    return Scaffold(
      appBar: const AppBar_Widget(
        showBack: false,
      ),
      body: SafeArea(
        child: isPortrait
            ? Obx(() {
                return ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  children: [
                    _buildResponsiveCard(
                      context: context,
                      isPortrait: true,
                      title: 'بث مباشر',
                      countText: '${homeGetxController.streams.length} بث متاح',
                      icon: Icons.play_circle_outline,
                      gradientColors: const [Colors.blue, Colors.green],
                      isLoading: homeGetxController.isLoadingStream.value,
                      onTap: () async {
                        await Get.toNamed('/live');
                        setState(() {});
                        enableWakeLock();
                      },
                      onRefresh: () {
                        if (homeGetxController.isLoadingMovieStream.value ||
                            homeGetxController.isLoadingSeriesStream.value) {
                          updateDialog();
                          return;
                        }
                        homeGetxController.getCategories(clearData: true);
                        homeGetxController.getStreams(clearData: true);
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildResponsiveCard(
                      context: context,
                      isPortrait: true,
                      title: 'أفلام',
                      countText:
                          '${homeGetxController.movieStreams.length} فلم متاح',
                      icon: Icons.movie_filter_outlined,
                      gradientColors: const [Colors.orange, Colors.redAccent],
                      isLoading: homeGetxController.isLoadingMovieStream.value,
                      onTap: () async {
                        await Get.toNamed('/movies');
                        setState(() {});
                        enableWakeLock();
                      },
                      onRefresh: () {
                        if (homeGetxController.isLoadingStream.value ||
                            homeGetxController.isLoadingSeriesStream.value) {
                          updateDialog();
                          return;
                        }
                        homeGetxController.getMovieCategories(clearData: true);
                        homeGetxController.getMovieStreams(clearData: true);
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildResponsiveCard(
                      context: context,
                      isPortrait: true,
                      title: 'مسلسلات',
                      countText:
                          '${homeGetxController.seriesStreams.length} مسلسل متاح',
                      icon: Icons.live_tv_rounded,
                      gradientColors: const [Colors.blue, Colors.deepPurple],
                      isLoading: homeGetxController.isLoadingSeriesStream.value,
                      onTap: () async {
                        await Get.toNamed('/series');
                        setState(() {});
                        enableWakeLock();
                      },
                      onRefresh: () async {
                        if (homeGetxController.isLoadingMovieStream.value ||
                            homeGetxController.isLoadingStream.value) {
                          updateDialog();
                          return;
                        }
                        await DatabaseHelper.instance
                            .deleteWatchProgressByContentType('series');
                        await homeGetxController.getSeriesCategories(
                            clearData: true);
                        await homeGetxController.getSeriesStreams(
                            clearData: true);
                      },
                    ),
                  ],
                );
              })
            : Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: screenWidth * 0.02, vertical: 24),
                child: Obx(() {
                  return Row(
                    children: [
                      Expanded(
                        child: _buildResponsiveCard(
                          context: context,
                          isPortrait: false,
                          title: 'بث مباشر',
                          countText: '${homeGetxController.streams.length} بث',
                          icon: Icons.play_circle_outline,
                          gradientColors: const [Colors.blue, Colors.green],
                          isLoading: homeGetxController.isLoadingStream.value,
                          onTap: () async {
                            await Get.toNamed('/live');
                            setState(() {});
                            enableWakeLock();
                          },
                          onRefresh: () {
                            if (homeGetxController.isLoadingMovieStream.value ||
                                homeGetxController
                                    .isLoadingSeriesStream.value) {
                              updateDialog();
                              return;
                            }
                            homeGetxController.getCategories(clearData: true);
                            homeGetxController.getStreams(clearData: true);
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildResponsiveCard(
                          context: context,
                          isPortrait: false,
                          title: 'أفلام',
                          countText:
                              '${homeGetxController.movieStreams.length} فلم',
                          icon: Icons.movie_filter_outlined,
                          gradientColors: const [
                            Colors.orange,
                            Colors.redAccent
                          ],
                          isLoading:
                              homeGetxController.isLoadingMovieStream.value,
                          onTap: () async {
                            await Get.toNamed('/movies');
                            setState(() {});
                            enableWakeLock();
                          },
                          onRefresh: () {
                            if (homeGetxController.isLoadingStream.value ||
                                homeGetxController
                                    .isLoadingSeriesStream.value) {
                              updateDialog();
                              return;
                            }
                            homeGetxController.getMovieCategories(
                                clearData: true);
                            homeGetxController.getMovieStreams(clearData: true);
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildResponsiveCard(
                          context: context,
                          isPortrait: false,
                          title: 'مسلسلات',
                          countText:
                              '${homeGetxController.seriesStreams.length} مسلسل',
                          icon: Icons.live_tv_rounded,
                          gradientColors: const [
                            Colors.blue,
                            Colors.deepPurple
                          ],
                          isLoading:
                              homeGetxController.isLoadingSeriesStream.value,
                          onTap: () async {
                            await Get.toNamed('/series');
                            setState(() {});
                            enableWakeLock();
                          },
                          onRefresh: () async {
                            if (homeGetxController.isLoadingMovieStream.value ||
                                homeGetxController.isLoadingStream.value) {
                              updateDialog();
                              return;
                            }
                            await DatabaseHelper.instance
                                .deleteWatchProgressByContentType('series');
                            homeGetxController.getSeriesCategories(
                                clearData: true);
                            homeGetxController.getSeriesStreams(
                                clearData: true);
                          },
                        ),
                      ),
                    ],
                  );
                }),
              ),
      ),
    );
  }

  Widget _buildResponsiveCard({
    required BuildContext context,
    required bool isPortrait,
    required String title,
    required String countText,
    required IconData icon,
    required List<Color> gradientColors,
    required bool isLoading,
    required VoidCallback onTap,
    required VoidCallback onRefresh,
  }) {
    if (isPortrait) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 145,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: gradientColors,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 8,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: Colors.white, size: 40),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            title,
                            style: AppStyles().font20(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            countText,
                            style: AppStyles().font14(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                bottom: 12,
                end: 16,
                child: InkWell(
                  onTap: onRefresh,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isLoading ? 'جاري التحديث' : 'تحديث',
                          style: AppStyles().font12(
                            color: Colors.white,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const SizedBox(width: 4),
                        isLoading
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.refresh,
                                size: 16,
                                color: Colors.white,
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: gradientColors,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 80),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: AppStyles().font20(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.bottomStart,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                height: 52,
                decoration: const BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        countText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppStyles().font14(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onRefresh,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isLoading ? 'جاري التحديث' : 'تحديث',
                              style: AppStyles().font12(color: Colors.white),
                            ),
                            const SizedBox(width: 4),
                            isLoading
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.refresh,
                                    size: 16, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // body: FijkView(
  //   player: controller,
  // ),
  //  expandedVideo
  //     ? InkWell(
  //         onTap: () {
  //           setState(() {
  //             showDetails = !showDetails;
  //           });
  //           Future.delayed(
  //             const Duration(
  //               seconds: 2,
  //             ),
  //             () {
  //               if (controller.value.state != FijkState.paused) {
  //                 setState(() {
  //                   showDetails = false;
  //                 });
  //               }
  //             },
  //           );
  //         },
  //         child: Container(
  //           width: Get.width,
  //           color: AppColors.blackColor,
  //           child: Expanded(
  //             child: Stack(
  //               children: [
  //                 SizedBox(
  //                   width: Get.width,
  //                   child: FijkView(player: controller),
  //                 ),
  //                 isLoading
  //                     ? const Positioned(
  //                         left: 0,
  //                         right: 0,
  //                         bottom: 0,
  //                         top: 0,
  //                         child: Center(
  //                           child: CircularProgressIndicator(),
  //                         ),
  //                       )
  //                     : const SizedBox(),
  //                 showDetails
  //                     ? Positioned(
  //                         top: 0,
  //                         bottom: 0,
  //                         left: 0,
  //                         right: 0,
  //                         child: Container(
  //                           color: AppColors.blackColor.withValues(alpha: 0.5),
  //                           child: Column(
  //                             mainAxisAlignment: MainAxisAlignment.center,
  //                             children: [
  //                               const Spacer(),
  //                               IconButton(
  //                                   onPressed: () async {
  //                                     if (controller.value.state !=
  //                                         FijkState.paused) {
  //                                       controller.pause();
  //                                       setState(() {
  //                                         showDetails = true;
  //                                       });
  //                                     } else {
  //                                       setState(() {
  //                                         isLoading = true;
  //                                       });
  //                                       try {
  //                                         var response = await http.get(
  //                                             Uri.parse(
  //                                                 '${ApiSettings.channelUrl}$streamId.ts'));
  //                                         if (response.statusCode == 200) {
  //                                           controller.setDataSource(
  //                                             '${ApiSettings.channelUrl}$streamId.ts',
  //                                             autoPlay: true,
  //                                           );
  //                                         } else {
  //                                           setState(() {
  //                                             controller.dispose();
  //                                             isLoading = false;
  //                                             errorText =
  //                                                 'Unable to load the stream';
  //                                           });
  //                                         }
  //                                       } catch (e) {
  //                                         setState(() {
  //                                           controller.dispose();
  //                                           isLoading = false;
  //                                           errorText =
  //                                               'Unable to load the stream';
  //                                         });
  //                                       }
  //                                       setState(() {
  //                                         showDetails = false;
  //                                       });
  //                                     }
  //                                   },
  //                                   icon: controller.value.state !=
  //                                           FijkState.paused
  //                                       ? const Icon(
  //                                           Icons.pause,
  //                                           color: AppColors.whiteColor,
  //                                         )
  //                                       : const Icon(Icons.play_arrow,
  //                                           color: AppColors.whiteColor)),
  //                               const Spacer(),
  //                               Align(
  //                                 alignment: AlignmentDirectional.centerEnd,
  //                                 child: IconButton(
  //                                     onPressed: () {
  //                                       setState(() {
  //                                         expandedVideo = false;
  //                                       });
  //                                     },
  //                                     icon: const Icon(
  //                                       Icons.fullscreen_exit,
  //                                       color: AppColors.whiteColor,
  //                                     )),
  //                               )
  //                             ],
  //                           ),
  //                         ))
  //                     : const SizedBox(),
  //               ],
  //             ),
  //           ),
  //         ),
  //       )
  //     : Row(
  //         children: [
  //           Container(
  //             padding: const EdgeInsets.symmetric(horizontal: 10),
  //             margin: const EdgeInsets.all(10),
  //             height: Get.height,
  //             width: 250,
  //             decoration: const BoxDecoration(
  //               color: Colors.pink,
  //             ),
  //             child: Column(
  //               children: [
  //                 Row(
  //                   mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //                   children: [
  //                     IconButton(
  //                         onPressed: () {
  //                           if (homeGetxController.categoryIndex.value >
  //                               0) {
  //                             homeGetxController.categoryIndex.value--;
  //                           } else {
  //                             homeGetxController.categoryIndex.value =
  //                                 homeGetxController.categories.length - 1;
  //                           }
  //                           homeGetxController.filterStreams();
  //                         },
  //                         icon: const Icon(
  //                           Icons.arrow_back_ios,
  //                           color: AppColors.whiteColor,
  //                           size: 15,
  //                         )),
  //                     Obx(() {
  //                       if (homeGetxController.isLoadingCategory.value) {
  //                         return const Text('');
  //                       } else if (homeGetxController
  //                           .categories.isNotEmpty) {
  //                         return Text(
  //                             homeGetxController
  //                                     .categories[homeGetxController
  //                                         .categoryIndex.value]
  //                                     .categoryName ??
  //                                 '',
  //                             style: AppStyles().font12(
  //                               color: AppColors.whiteColor,
  //                               fontWeight: FontWeight.w300,
  //                             ));
  //                       } else {
  //                         return Text('',
  //                             style: AppStyles().font12(
  //                               color: AppColors.whiteColor,
  //                               fontWeight: FontWeight.w300,
  //                             ));
  //                       }
  //                     }),
  //                     IconButton(
  //                         onPressed: () {
  //                           if (homeGetxController.categoryIndex.value <
  //                               homeGetxController.categories.length - 1) {
  //                             homeGetxController.categoryIndex.value++;
  //                           } else {
  //                             homeGetxController.categoryIndex.value = 0;
  //                           }
  //                           homeGetxController.filterStreams();
  //                         },
  //                         icon: const Icon(
  //                           Icons.arrow_forward_ios,
  //                           size: 15,
  //                           color: AppColors.whiteColor,
  //                         )),
  //                   ],
  //                 ),
  //                 const Divider(),
  //                 Expanded(child: Obx(() {
  //                   if (homeGetxController.isLoadingStream.value) {
  //                     return const Center(
  //                       child: CircularProgressIndicator(
  //                         color: AppColors.whiteColor,
  //                       ),
  //                     );
  //                   } else if (homeGetxController
  //                       .streamsFilterd.isNotEmpty) {
  //                     return ListView.separated(
  //                         separatorBuilder: (context, index) {
  //                           return const Divider();
  //                         },
  //                         shrinkWrap: true,
  //                         itemCount:
  //                             homeGetxController.streamsFilterd.length,
  //                         padding: const EdgeInsets.symmetric(vertical: 3),
  //                         itemBuilder: (context, index) {
  //                           return InkWell(
  //                             onTap: () async {
  //                               print(
  //                                   '================${ApiSettings.channelUrl}${homeGetxController.streamsFilterd[index].streamId}${homeGetxController.streamsFilterd[index].streamType == 'live' ? '.ts' : '.mp4'}');

  //                               streamId = homeGetxController
  //                                   .streamsFilterd[index].streamId;
  //                               setState(() {
  //                                 isLoading = true;
  //                                 errorText = '';
  //                               });
  //                               try {
  //                                 var response = await http.get(Uri.parse(
  //                                     '${ApiSettings.channelUrl}${homeGetxController.streamsFilterd[index].streamId}${homeGetxController.streamsFilterd[index].streamType == 'live' ? '.ts' : '.mp4'}'));

  //                                 if (response.statusCode == 200) {
  //                                   controller.setDataSource(
  //                                     '${ApiSettings.channelUrl}${homeGetxController.streamsFilterd[index].streamId}${homeGetxController.streamsFilterd[index].streamType == 'live' ? '.ts ' : '.mp4'}',
  //                                     autoPlay: true,
  //                                   );
  //                                 } else {
  //                                   setState(() {
  //                                     controller.dispose();
  //                                     isLoading = false;
  //                                     errorText =
  //                                         'Unable to load the stream';
  //                                   });
  //                                 }
  //                               } catch (e) {
  //                                 setState(() {
  //                                   controller.dispose();
  //                                   isLoading = false;
  //                                   errorText = 'Unable to load the stream';
  //                                 });
  //                               }
  //                             },
  //                             child: Row(
  //                               mainAxisAlignment:
  //                                   MainAxisAlignment.spaceBetween,
  //                               children: [
  //                                 Row(
  //                                   children: [
  //                                     Text((index + 1).toString(),
  //                                         style: AppStyles().font12(
  //                                           color: AppColors.whiteColor,
  //                                           fontWeight: FontWeight.w300,
  //                                         )),
  //                                     const SizedBox(
  //                                       width: 10,
  //                                     ),
  //                                     //صورة ابقناة
  //                                     // homeGetxController
  //                                     //                 .streamsFilterd[index]
  //                                     //                 .streamIcon !=
  //                                     //             null &&
  //                                     //         homeGetxController
  //                                     //             .streamsFilterd[index]
  //                                     //             .streamIcon!
  //                                     //             .isNotEmpty
  //                                     //     ? Image.network(
  //                                     //         homeGetxController
  //                                     //             .streamsFilterd[index]
  //                                     //             .streamIcon!,
  //                                     //         width: 40,
  //                                     //         height: 40,
  //                                     //       )
  //                                     //     :
  //                                     Image.asset(
  //                                       'images/new_logo.jpg',
  //                                       color: Colors.white,
  //                                       width: 40,
  //                                       height: 40,
  //                                     ),
  //                                   ],
  //                                 ),
  //                                 Row(
  //                                   mainAxisAlignment:
  //                                       MainAxisAlignment.spaceBetween,
  //                                   children: [
  //                                     SizedBox(
  //                                       width: 100,
  //                                       child: Text(
  //                                           homeGetxController
  //                                                   .streamsFilterd[index]
  //                                                   .name ??
  //                                               'Name',
  //                                           textAlign: TextAlign.end,
  //                                           style: AppStyles().font12(
  //                                             color: AppColors.whiteColor,
  //                                             fontWeight: FontWeight.w300,
  //                                           )),
  //                                     ),
  //                                   ],
  //                                 ),
  //                               ],
  //                             ),
  //                           );
  //                         });
  //                   } else {
  //                     return Expanded(
  //                       child: Center(
  //                         child: Text('No Data'.tr,
  //                             style: AppStyles().font12(
  //                               color: AppColors.whiteColor,
  //                               fontWeight: FontWeight.w300,
  //                             )),
  //                       ),
  //                     );
  //                   }
  //                 })),
  //               ],
  //             ),
  //           ),
  //           // controller.isPlayable()
  //           //     ? Padding(
  //           //         padding: const EdgeInsets.all(8.0),
  //           //         child: InkWell(
  //           //           onTap: () {
  //           //             setState(() {
  //           //               showDetails = !showDetails;
  //           //             });
  //           //             Future.delayed(
  //           //               const Duration(
  //           //                 seconds: 2,
  //           //               ),
  //           //               () {
  //           //                 if (controller.value.state !=
  //           //                     FijkState.paused) {
  //           //                   setState(() {
  //           //                     showDetails = false;
  //           //                   });
  //           //                 }
  //           //               },
  //           //             );
  //           //           },
  //           //           child: Container(
  //           //             color: AppColors.blackColor,
  //           //             child: Expanded(
  //           //               child: Stack(
  //           //                 children: [
  //           //                   AspectRatio(
  //           //                     aspectRatio: controller!.value.aspectRatio,
  //           //                     child: VideoPlayer(controller!),
  //           //                   ),
  //           //                   isLoading
  //           //                       ? const Positioned(
  //           //                           left: 0,
  //           //                           right: 0,
  //           //                           bottom: 0,
  //           //                           top: 0,
  //           //                           child: Center(
  //           //                             child: CircularProgressIndicator(),
  //           //                           ),
  //           //                         )
  //           //                       : const SizedBox(),
  //           //                   showDetails
  //           //                       ? Positioned(
  //           //                           top: 0,
  //           //                           bottom: 0,
  //           //                           left: 0,
  //           //                           right: 0,
  //           //                           child: Container(
  //           //                             color: AppColors.blackColor
  //           //                                 .withValues(alpha: 0.5),
  //           //                             child: Column(
  //           //                               mainAxisAlignment:
  //           //                                   MainAxisAlignment.center,
  //           //                               children: [
  //           //                                 const Spacer(),
  //           //                                 IconButton(
  //           //                                     onPressed: () async {
  //           //                                       if (controller!
  //           //                                           .value.isPlaying) {
  //           //                                         controller!.pause();
  //           //                                         setState(() {
  //           //                                           showDetails = true;
  //           //                                         });
  //           //                                       } else {
  //           //                                         setState(() {
  //           //                                           isLoading = true;
  //           //                                         });
  //           //                                         try {
  //           //                                           var response = await http
  //           //                                               .get(Uri.parse(
  //           //                                                   '${ApiSettings.channelUrl}$streamId.ts'));
  //           //                                           if (response
  //           //                                                   .statusCode ==
  //           //                                               200) {
  //           //                                             controller =
  //           //                                                 VideoPlayerController
  //           //                                                     .networkUrl(
  //           //                                               Uri.parse(
  //           //                                                   '${ApiSettings.channelUrl}$streamId.ts'),
  //           //                                             )..initialize()
  //           //                                                       .then(
  //           //                                                           (_) {
  //           //                                                     setState(
  //           //                                                         () {
  //           //                                                       isLoading =
  //           //                                                           false;
  //           //                                                       controller!
  //           //                                                           .play();
  //           //                                                     });
  //           //                                                   }).asStream();
  //           //                                           } else {
  //           //                                             setState(() {
  //           //                                               controller
  //           //                                                   ?.dispose();
  //           //                                               isLoading = false;
  //           //                                               errorText =
  //           //                                                   'Unable to load the stream';
  //           //                                             });
  //           //                                           }
  //           //                                         } catch (e) {
  //           //                                           setState(() {
  //           //                                             controller
  //           //                                                 ?.dispose();
  //           //                                             isLoading = false;
  //           //                                             errorText =
  //           //                                                 'Unable to load the stream';
  //           //                                           });
  //           //                                         }
  //           //                                         setState(() {
  //           //                                           showDetails = false;
  //           //                                         });
  //           //                                       }
  //           //                                     },
  //           //                                     icon: controller!
  //           //                                             .value.isPlaying
  //           //                                         ? const Icon(
  //           //                                             Icons.pause,
  //           //                                             color: AppColors
  //           //                                                 .whiteColor,
  //           //                                           )
  //           //                                         : const Icon(
  //           //                                             Icons.play_arrow,
  //           //                                             color: AppColors
  //           //                                                 .whiteColor)),
  //           //                                 const Spacer(),
  //           //                                 Align(
  //           //                                   alignment:
  //           //                                       AlignmentDirectional
  //           //                                           .centerEnd,
  //           //                                   child: IconButton(
  //           //                                       onPressed: () {
  //           //                                         setState(() {
  //           //                                           expandedVideo = true;
  //           //                                         });
  //           //                                       },
  //           //                                       icon: const Icon(
  //           //                                         Icons.fullscreen,
  //           //                                         color: AppColors
  //           //                                             .whiteColor,
  //           //                                       )),
  //           //                                 )
  //           //                               ],
  //           //                             ),
  //           //                           ))
  //           //                       : const SizedBox(),
  //           //                 ],
  //           //               ),
  //           //             ),
  //           //           ),
  //           //         ),
  //           //       )
  //               // : Expanded(
  //               //     child: Stack(
  //               //       children: [
  //               //         Center(
  //               //           child: Text(
  //               //             errorText,
  //               //           ),
  //               //         ),
  //               //         isLoading
  //               //             ? const Center(
  //               //                 child: CircularProgressIndicator(),
  //               //               )
  //               //             : const SizedBox(),
  //               //       ],
  //               //     ),
  //               //   ),
  //           // Expanded(
  //           //     child: AspectRatio(
  //           //   aspectRatio: _videoPlayerController.value.aspectRatio,
  //           //   child: VideoPlayer(_videoPlayerController),
  //           // )),
  //           // Expanded(
  //           //   child: Padding(
  //           //     padding: const EdgeInsets.all(8.0),
  //           //     child: FutureBuilder(
  //           //       future: _initializeVideoPlayerFuture,
  //           //       builder: (context, snapshot) {
  //           //         if (snapshot.connectionState == ConnectionState.done) {
  //           //           return AspectRatio(
  //           //             aspectRatio: _videoPlayerController.value.aspectRatio,
  //           //             child: VideoPlayer(_videoPlayerController),
  //           //           );
  //           //         } else {
  //           //           return const Center(
  //           //             child: CircularProgressIndicator(),
  //           //           );
  //           //         }
  //           //       },
  //           //     ),
  //           //   ),
  //           // ),
  //           // showSearch
  //           //     ? Expanded(
  //           //         child: Obx(() {
  //           //           return ListView.separated(
  //           //               separatorBuilder: (context, index) {
  //           //                 return const Divider();
  //           //               },
  //           //               shrinkWrap: true,
  //           //               itemCount:
  //           //                   homeGetxController.searchFilterd.length,
  //           //               padding: const EdgeInsets.symmetric(vertical: 3),
  //           //               itemBuilder: (context, index) {
  //           //                 return InkWell(
  //           //                   onTap: () async {
  //           //                     streamId = homeGetxController
  //           //                         .searchFilterd[index].streamId;
  //           //                     setState(() {
  //           //                       isLoading = true;
  //           //                       errorText = '';
  //           //                       showSearch = false;
  //           //                       searchController.clear();
  //           //                       homeGetxController.searchStreams(
  //           //                           search: '');
  //           //                     });
  //           //                     try {
  //           //                       var response = await http.get(Uri.parse(
  //           //                           '${ApiSettings.channelUrl}${homeGetxController.searchFilterd[index].streamId}${homeGetxController.searchFilterd[index].streamType == 'live' ? '.ts' : '.mp4'}'));
  //           //                       if (response.statusCode == 200) {
  //           //                         controller =
  //           //                             VideoPlayerController.networkUrl(
  //           //                           Uri.parse(
  //           //                               '${ApiSettings.channelUrl}${homeGetxController.searchFilterd[index].streamId}'),
  //           //                         )..initialize().then((_) {
  //           //                                 setState(() {
  //           //                                   isLoading = false;
  //           //                                   controller!.play();
  //           //                                 });
  //           //                               });
  //           //                       } else {
  //           //                         setState(() {
  //           //                           controller?.dispose();
  //           //                           isLoading = false;
  //           //                           errorText =
  //           //                               'Unable to load the stream';
  //           //                         });
  //           //                       }
  //           //                     } catch (e) {
  //           //                       setState(() {
  //           //                         controller?.dispose();
  //           //                         isLoading = false;
  //           //                         errorText = 'Unable to load the stream';
  //           //                       });
  //           //                     }
  //           //                   },
  //           //                   child: Row(
  //           //                     mainAxisAlignment: MainAxisAlignment.center,
  //           //                     children: [
  //           //                       Row(
  //           //                         children: [
  //           //                           Text((index + 1).toString(),
  //           //                               style: AppStyles().font12(
  //           //                                 color: AppColors.whiteColor,
  //           //                                 fontWeight: FontWeight.w300,
  //           //                               )),
  //           //                           const SizedBox(
  //           //                             width: 10,
  //           //                           ),
  //           //                           //صورة ابقناة
  //           //                           // homeGetxController
  //           //                           //             .searchFilterd[index]
  //           //                           //             .streamIcon !=
  //           //                           //         null
  //           //                           //     ? Image.network(
  //           //                           //         homeGetxController
  //           //                           //             .searchFilterd[index]
  //           //                           //             .streamIcon!,
  //           //                           //         width: 40,
  //           //                           //         height: 40,
  //           //                           //       )
  //           //                           //     :
  //           //                           Image.asset(
  //           //                             'images/new_logo.jpg',
  //           //                             color: Colors.white,
  //           //                             width: 40,
  //           //                             height: 40,
  //           //                           ),
  //           //                         ],
  //           //                       ),
  //           //                       Row(
  //           //                         mainAxisAlignment:
  //           //                             MainAxisAlignment.start,
  //           //                         children: [
  //           //                           SizedBox(
  //           //                             width: 100,
  //           //                             child: Text(
  //           //                                 homeGetxController
  //           //                                         .searchFilterd[index]
  //           //                                         .name ??
  //           //                                     'Name',
  //           //                                 textAlign: TextAlign.end,
  //           //                                 style: AppStyles().font12(
  //           //                                   color: AppColors.blackColor,
  //           //                                   fontWeight: FontWeight.w300,
  //           //                                 )),
  //           //                           ),
  //           //                         ],
  //           //                       ),
  //           //                     ],
  //           //                   ),
  //           //                 );
  //           //               });
  //           //         }),
  //           //       )
  //           //     : const SizedBox()
  //         ],
  //       ),
  // ));

  void getContact() async {
    contactModel = await ApiController().getContact();
  }
}
// }
