import 'dart:convert';

import 'package:http/http.dart' as http;

class InstalledAppVersion {
  const InstalledAppVersion({required this.version, required this.buildNumber});

  final String version;
  final String buildNumber;

  String get label => buildNumber.isEmpty ? version : '$version+$buildNumber';
}

enum AppUpdateStatus { available, current, noRelease, unconfigured, failed }

class AppUpdateResult {
  const AppUpdateResult(this.status, {this.latest, this.releasePage});

  final AppUpdateStatus status;
  final InstalledAppVersion? latest;
  final Uri? releasePage;
}

/// Release metadata is public and independent of the user's bookkeeping server.
class AppUpdateService {
  const AppUpdateService({
    required this.installed,
    required this.platform,
    this.channel = 'stable',
    this.manifestUrl = '',
    this.httpClient,
  });

  final InstalledAppVersion installed;
  final String platform;
  final String channel;
  final String manifestUrl;
  final http.Client? httpClient;

  Future<AppUpdateResult> check() async {
    if (manifestUrl.isEmpty || channel.isEmpty) {
      return const AppUpdateResult(AppUpdateStatus.unconfigured);
    }
    if (platform != 'android' && platform != 'ios') {
      return const AppUpdateResult(AppUpdateStatus.noRelease);
    }
    final client = httpClient ?? http.Client();
    try {
      return await _check(client).timeout(const Duration(seconds: 10));
    } on Exception {
      return const AppUpdateResult(AppUpdateStatus.failed);
    } finally {
      if (httpClient == null) client.close();
    }
  }

  Future<AppUpdateResult> _check(http.Client client) async {
    final manifest = await _readManifest(client);
    final channels = _object(manifest['channels']);
    final releases = channels[channel];
    final entry = releases == null ? null : _object(releases)[platform];
    if (entry == null) return const AppUpdateResult(AppUpdateStatus.noRelease);

    final release = _object(entry);
    final version = release['version'];
    final buildNumber = release['build_number'];
    final installedBuild = int.tryParse(installed.buildNumber);
    if (version is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        buildNumber is! int ||
        buildNumber <= 0 ||
        installedBuild == null ||
        installedBuild <= 0) {
      throw const FormatException('Invalid release version or build number');
    }
    final releasePage = _httpsUri(release['release_url']);
    final semverCmp = _compareSemver(version, installed.version);
    if (semverCmp == null ||
        semverCmp < 0 ||
        (semverCmp == 0 && buildNumber <= installedBuild)) {
      return const AppUpdateResult(AppUpdateStatus.current);
    }
    return AppUpdateResult(
      AppUpdateStatus.available,
      latest: InstalledAppVersion(
        version: version,
        buildNumber: buildNumber.toString(),
      ),
      releasePage: releasePage,
    );
  }

  static int? _compareSemver(String a, String b) {
    List<int>? parse(String s) {
      final parts = s.trim().split('.');
      if (parts.length != 3) return null;
      final out = <int>[];
      for (final p in parts) {
        final v = int.tryParse(p);
        if (v == null || v < 0) return null;
        out.add(v);
      }
      return out;
    }

    final pa = parse(a);
    final pb = parse(b);
    if (pa == null || pb == null) return null;
    for (var i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  Future<Map<String, dynamic>> _readManifest(http.Client client) async {
    var uri = _httpsUri(manifestUrl);
    for (var redirects = 0; redirects <= 5; redirects++) {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['accept'] = 'application/json';
      final response = await client.send(request);
      if (response.statusCode == 200) {
        const maxBytes = 64 * 1024;
        final rawBytes = <int>[];
        await for (final chunk in response.stream) {
          if (rawBytes.length + chunk.length > maxBytes) {
            throw const FormatException('Release manifest is too large');
          }
          rawBytes.addAll(chunk);
        }
        return _object(jsonDecode(utf8.decode(rawBytes)));
      }
      await response.stream.drain<void>();
      final location = response.headers['location'];
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
          location == null ||
          location.isEmpty) {
        throw const FormatException('Release manifest is unavailable');
      }
      uri = _httpsUri(uri.resolve(location).toString());
    }
    throw const FormatException('Too many release manifest redirects');
  }

  static Map<String, dynamic> _object(Object? value) {
    if (value is Map<String, dynamic>) return value;
    throw const FormatException('Invalid release manifest');
  }

  static Uri _httpsUri(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Release URLs must use HTTPS');
    }
    return uri;
  }
}
