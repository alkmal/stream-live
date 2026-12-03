import 'package:iptv/model/edu_model_parsing.dart';

class EduLesson {
  final int id;
  final String name;
  final int unitId;
  final String? lessonLink;
  final String? lessonLinkType; // 'YT' = YouTube, 'VI' = Video, 'LI' = Link
  final String? backupLink;
  final String? videoFile;
  final String? downloadLink;
  final String? downloadLink2;
  final int myOrder;
  bool isWatched;

  EduLesson({
    required this.id,
    required this.name,
    required this.unitId,
    this.lessonLink,
    this.lessonLinkType,
    this.backupLink,
    this.videoFile,
    this.downloadLink,
    this.downloadLink2,
    required this.myOrder,
    this.isWatched = false,
  });

  bool get isYoutube => lessonLinkType == 'YT' || youtubeId != null;
  bool get isVideo => lessonLinkType == 'VI' || directVideoUrl != null;

  /// A link that can be played by the HTML/native video player.
  /// Page links (such as Vidyard's /watch/ page) are intentionally excluded.
  String? get directVideoUrl {
    final candidates = <String?>[
      videoFile,
      downloadLink,
      downloadLink2,
      backupLink,
      if (lessonLinkType?.trim().toUpperCase() != 'YT') lessonLink,
    ];
    for (final candidate in candidates) {
      final value = candidate?.trim();
      if (value != null && _isDirectMediaUrl(value)) return value;
    }

    // Some APIs mark a signed, extensionless media URL as type VI.
    final lesson = lessonLink?.trim();
    if (lessonLinkType?.trim().toUpperCase() == 'VI' &&
        lesson != null &&
        _isHttpUrl(lesson) &&
        !_looksLikeYoutubeUrl(lesson)) {
      return lesson;
    }
    return null;
  }

  bool _isDirectMediaUrl(String value) {
    if (!_isHttpUrl(value) || _looksLikeYoutubeUrl(value)) return false;
    final path = Uri.parse(value).path.toLowerCase();
    return const {
      '.mp4',
      '.m4v',
      '.mov',
      '.webm',
      '.ogg',
      '.ogv',
      '.m3u8',
    }.any(path.endsWith);
  }

  bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String? get youtubeUrl {
    final link = lessonLink?.trim();
    if (link == null || link.isEmpty) return null;
    final id = youtubeId;
    if (id != null && id.isNotEmpty) {
      return Uri.https('www.youtube.com', '/watch', {'v': id}).toString();
    }
    return _looksLikeYoutubeUrl(link) ? link : null;
  }

  String? get youtubeId {
    final link = lessonLink?.trim();
    if (link == null || link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    final isYoutubeHost = host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be' ||
        host == 'youtube-nocookie.com' ||
        host.endsWith('.youtube-nocookie.com');
    if (!isYoutubeHost) return null;
    if (uri.queryParameters.containsKey('v')) return uri.queryParameters['v'];
    if (host == 'youtu.be') {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    for (final marker in ['embed', 'shorts', 'live']) {
      final markerIndex = uri.pathSegments.indexOf(marker);
      if (markerIndex >= 0 && markerIndex + 1 < uri.pathSegments.length) {
        return uri.pathSegments[markerIndex + 1];
      }
    }
    return null;
  }

  bool _looksLikeYoutubeUrl(String link) {
    final host = Uri.tryParse(link)?.host.toLowerCase() ?? '';
    return host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be' ||
        host.endsWith('.youtube-nocookie.com');
  }

  factory EduLesson.fromJson(Map<String, dynamic> json) {
    return EduLesson(
      id: eduInt(json['id']),
      name: eduString(json['name_ar'] ?? json['name']),
      unitId: eduRelatedId(json['unit']) ?? 0,
      lessonLink: json['lesson_link']?.toString(),
      lessonLinkType: json['lesson_link_type']?.toString(),
      backupLink: json['backup_link']?.toString(),
      videoFile: json['video_file']?.toString(),
      downloadLink: json['download_link']?.toString(),
      downloadLink2: json['download_link2']?.toString(),
      myOrder: eduInt(json['my_order']),
      isWatched: eduBool(json['is_watched']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'unit_id': unitId,
      'lesson_link': lessonLink,
      'lesson_link_type': lessonLinkType,
      'backup_link': backupLink,
      // Keep the alternate direct file in the existing local cache column.
      'video_file': directVideoUrl ?? videoFile ?? downloadLink2,
      'download_link': downloadLink,
      'my_order': myOrder,
      'is_watched': isWatched ? 1 : 0,
    };
  }

  factory EduLesson.fromMap(Map<String, dynamic> map) {
    return EduLesson(
      id: eduInt(map['id']),
      name: eduString(map['name']),
      unitId: eduInt(map['unit_id']),
      lessonLink: map['lesson_link']?.toString(),
      lessonLinkType: map['lesson_link_type']?.toString(),
      backupLink: map['backup_link']?.toString(),
      videoFile: map['video_file']?.toString(),
      downloadLink: map['download_link']?.toString(),
      myOrder: eduInt(map['my_order']),
      isWatched: eduBool(map['is_watched']),
    );
  }
}
