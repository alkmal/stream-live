import 'package:flutter/material.dart';

class WebHlsPlayer extends StatelessWidget {
  final String url;
  final String title;
  final bool? isLive;

  const WebHlsPlayer({
    super.key,
    required this.url,
    required this.title,
    this.isLive,
  });

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
