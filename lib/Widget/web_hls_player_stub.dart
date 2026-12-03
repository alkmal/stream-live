import 'package:flutter/material.dart';

class WebHlsPlayer extends StatelessWidget {
  final String url;
  final String title;
  final bool? isLive;
  final bool showMuteFullscreenControls;

  const WebHlsPlayer({
    super.key,
    required this.url,
    required this.title,
    this.isLive,
    this.showMuteFullscreenControls = true,
  });

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
