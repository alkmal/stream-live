import 'package:iptv/model/stream_model.dart';
import 'package:iptv/shared_preferences/shared_pref_controller.dart';

String streamPlaybackUrl(
  StreamModel stream, {
  bool browserCompatible = false,
}) {
  final directSource = directPlaybackUrl(stream.directSource);
  if (directSource.isNotEmpty) return directSource;

  final type = _normalizeType(stream.streamType);
  if (type.isEmpty) return '';
  return contentPlaybackUrl(
    contentId: stream.streamId,
    type: type,
    extension: type == 'live'
        ? null
        : streamPlaybackExtension(stream, browserCompatible: browserCompatible),
  );
}

String streamPlaybackExtension(
  StreamModel stream, {
  bool browserCompatible = false,
}) {
  final raw =
      stream.containerExtension?.trim().replaceFirst('.', '').toLowerCase() ??
          '';
  final extension = RegExp(r'^[a-z0-9]{1,12}$').hasMatch(raw) ? raw : 'mp4';
  if (browserCompatible &&
      {'mkv', 'avi', 'wmv', 'flv', 'mov', 'mpeg', 'mpg'}.contains(extension)) {
    // The media proxy remuxes these containers to fragmented MP4 for web playback.
    return 'mp4';
  }
  return extension;
}

String directPlaybackUrl(dynamic source) {
  final normalized = _normalizeDirectSource(source);
  if (normalized.isEmpty) return '';
  return normalizeLivePlaybackUrl(_addDeviceIdToAppStream(normalized));
}

/// Old app versions saved our generated live HLS URLs. That endpoint builds a
/// synthetic playlist over a continuous TS stream, so normalize those URLs to
/// the direct TS endpoint consumed by mpegts.js.
String normalizeLivePlaybackUrl(String source) {
  final uri = Uri.tryParse(source);
  if (uri == null) return source;

  const appStreamHosts = {
    'streams.alkmal.com',
    'iptv.alkmal.com',
    'alkmal.com',
  };
  final configuredHost = _serverBaseUri()?.host.toLowerCase();
  final isPlatformHost = appStreamHosts.contains(uri.host.toLowerCase()) ||
      (configuredHost != null && uri.host.toLowerCase() == configuredHost);
  final segments = uri.pathSegments.toList();
  if (!isPlatformHost ||
      !segments.any((segment) => segment.toLowerCase() == 'live') ||
      segments.isEmpty ||
      !segments.last.toLowerCase().endsWith('.m3u8')) {
    return source;
  }

  final lastSegment = segments.last;
  segments[segments.length - 1] =
      '${lastSegment.substring(0, lastSegment.length - 5)}.ts';
  return uri.replace(pathSegments: segments).toString();
}

String playbackUrlWithSession(String source, String sessionId) {
  final uri = Uri.tryParse(source);
  final baseUri = _serverBaseUri();
  const appStreamHosts = {
    'streams.alkmal.com',
    'iptv.alkmal.com',
    'alkmal.com',
  };
  final isPlatformHost = uri != null &&
      (appStreamHosts.contains(uri.host.toLowerCase()) ||
          (baseUri != null &&
              uri.host.toLowerCase() == baseUri.host.toLowerCase()));
  final isMediaPath = uri != null &&
      uri.pathSegments.any((segment) =>
          {'live', 'movie', 'series'}.contains(segment.toLowerCase()));
  if (uri == null ||
      sessionId.trim().isEmpty ||
      !isPlatformHost ||
      !isMediaPath) {
    return source;
  }

  final query = Map<String, String>.from(uri.queryParameters)
    ..['playback-session'] = sessionId;
  return uri.replace(queryParameters: query).toString();
}

String _addDeviceIdToAppStream(String source) {
  final uri = Uri.tryParse(source);
  final serverUri = _serverBaseUri();
  final deviceId = SharedPrefController().deviceId?.trim() ?? '';
  const appStreamHosts = {
    'streams.alkmal.com',
    'iptv.alkmal.com',
    'alkmal.com',
  };
  final isPlatformStreamHost =
      uri != null && appStreamHosts.contains(uri.host.toLowerCase());
  final isConfiguredStreamHost =
      uri != null && serverUri != null && uri.host == serverUri.host;
  if (uri == null ||
      deviceId.isEmpty ||
      uri.queryParameters.containsKey('device-id') ||
      !(isPlatformStreamHost || isConfiguredStreamHost) ||
      !uri.pathSegments.any((segment) =>
          {'live', 'movie', 'series'}.contains(segment.toLowerCase()))) {
    return source;
  }

  final query = Map<String, String>.from(uri.queryParameters)
    ..['device-id'] = deviceId;
  return uri.replace(queryParameters: query).toString();
}

String contentPlaybackUrl({
  required Object? contentId,
  required String type,
  String? extension,
}) {
  final preferences = SharedPrefController();
  final id = contentId?.toString().trim() ?? '';
  final normalizedType = _normalizeType(type);
  final username = preferences.name.trim();
  final password = preferences.password.trim();
  if (id.isEmpty ||
      normalizedType.isEmpty ||
      username.isEmpty ||
      password.isEmpty) {
    return '';
  }

  final baseUri = _serverBaseUri();
  if (baseUri == null) return '';

  // This proxy's .m3u8 route wraps a continuous TS source in fake segments.
  // Live playback must use the original TS endpoint; m3u8 direct sources are
  // still supported by WebHlsPlayer when they come from an external provider.
  final normalizedExtension =
      normalizedType == 'live' ? 'ts' : _normalizeExtension(extension ?? 'mp4');
  final fileName = '$id.$normalizedExtension';
  final deviceId = preferences.deviceId?.trim() ?? '';
  final pathPrefix = baseUri.pathSegments
      .where((segment) => segment.isNotEmpty)
      .where((segment) => !{
            'player_api.php',
            'get.php',
            'panel_api.php',
          }.contains(segment.toLowerCase()))
      .toList();

  final uri = baseUri.replace(
    pathSegments: [
      ...pathPrefix,
      normalizedType,
      username,
      password,
      fileName,
    ],
    queryParameters:
        deviceId.isEmpty ? const <String, String>{} : {'device-id': deviceId},
    fragment: null,
  );
  return _serializeUri(uri, preservePort: _configuredPort(baseUri));
}

String _normalizeType(String? value) {
  switch ((value ?? '').trim().toLowerCase()) {
    case 'live':
      return 'live';
    case 'movie':
    case 'vod':
      return 'movie';
    case 'series':
      return 'series';
    case '':
      return 'live';
    default:
      return '';
  }
}

String _normalizeExtension(String value) {
  final extension = value.trim().replaceFirst(RegExp(r'^\.'), '');
  return RegExp(r'^[a-zA-Z0-9]{1,12}$').hasMatch(extension)
      ? extension.toLowerCase()
      : 'mp4';
}

Uri? _serverBaseUri() {
  final preferences = SharedPrefController();
  final rawServer = preferences.url.trim();
  if (rawServer.isEmpty) return null;

  final configuredProtocol = preferences.serverProtocol
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r':/*$'), '');
  final protocol = configuredProtocol.isEmpty
      ? (preferences.httpsPort.trim().isNotEmpty ? 'https' : 'http')
      : configuredProtocol;
  final source =
      rawServer.contains('://') ? rawServer : '$protocol://$rawServer';
  final parsed = Uri.tryParse(source);
  if (parsed == null || parsed.host.isEmpty || parsed.scheme.isEmpty) {
    return null;
  }
  if (parsed.scheme != 'http' && parsed.scheme != 'https') return null;

  if (parsed.hasPort) return parsed;
  final portValue = parsed.scheme == 'http'
      ? preferences.port.trim()
      : preferences.httpsPort.trim();
  final port = int.tryParse(portValue);
  if (port == null || port < 1 || port > 65535) return parsed;
  return parsed.replace(port: port);
}

String _normalizeDirectSource(dynamic value) {
  final source = value?.toString().trim() ?? '';
  if (source.isEmpty) return '';

  final uri = Uri.tryParse(source);
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
    return uri.toString();
  }

  final baseUri = _serverBaseUri();
  if (baseUri == null) return '';
  if (source.startsWith('//')) return '${baseUri.scheme}:$source';
  final relativeUri = uri ?? Uri.tryParse(Uri.encodeComponent(source));
  if (relativeUri == null) return '';
  final resolved = baseUri.resolveUri(relativeUri);
  return _serializeUri(resolved, preservePort: _configuredPort(baseUri));
}

int? _configuredPort(Uri uri) {
  if (uri.hasPort) return uri.port;
  final preferences = SharedPrefController();
  final value = uri.scheme == 'http'
      ? preferences.port.trim()
      : preferences.httpsPort.trim();
  final port = int.tryParse(value);
  return port != null && port >= 1 && port <= 65535 ? port : null;
}

String _serializeUri(Uri uri, {required int? preservePort}) {
  final value = uri.toString();
  if (preservePort == null) return value;

  final schemeEnd = value.indexOf('://');
  if (schemeEnd < 0) return value;
  final authorityStart = schemeEnd + 3;
  final authorityEndCandidates = [
    value.indexOf('/', authorityStart),
    value.indexOf('?', authorityStart),
    value.indexOf('#', authorityStart),
  ].where((index) => index >= 0);
  final authorityEnd = authorityEndCandidates.isEmpty
      ? value.length
      : authorityEndCandidates
          .reduce((left, right) => left < right ? left : right);
  final authority = value.substring(authorityStart, authorityEnd);
  final hostStart = authority.lastIndexOf('@') + 1;
  final hostAndPort = authority.substring(hostStart);
  if (hostAndPort.endsWith(':$preservePort')) return value;

  return '${value.substring(0, authorityEnd)}:$preservePort${value.substring(authorityEnd)}';
}
