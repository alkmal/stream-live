import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

Future<void> shareAppRoute({
  required String route,
  required String title,
  BuildContext? context,
}) async {
  final normalizedRoute = route.startsWith('/') ? route : '/$route';
  final url = Uri(
    scheme: 'https',
    host: 'streams.alkmal.com',
    path: '/web/',
    fragment: normalizedRoute,
  ).toString();
  final renderObject = context?.findRenderObject();
  final shareOrigin = renderObject is RenderBox && renderObject.hasSize
      ? renderObject.localToGlobal(Offset.zero) & renderObject.size
      : null;

  try {
    await SharePlus.instance.share(
      ShareParams(
        title: title,
        text: '$title\n$url',
        sharePositionOrigin: shareOrigin,
      ),
    );
  } catch (_) {
    Get.snackbar(
      'تعذّرت المشاركة',
      'حاول مرة أخرى بعد قليل.',
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(12),
    );
  }
}
