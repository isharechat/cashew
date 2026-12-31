import 'dart:convert';

import 'package:cashew_app/core/network/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const source = 'https://release.example/updates.json';
  const installed = InstalledAppVersion(version: '1.2.0', buildNumber: '41');
  const android = {
    'version': '1.2.0',
    'build_number': 42,
    'release_url': 'https://release.example/v1.2.0',
  };

  MockClient publish(Object entry) => MockClient((request) async {
    expect(request.url.toString(), source);
    expect(request.headers['authorization'], isNull);
    return http.Response(
      jsonEncode({
        'channels': {
          'stable': {'android': entry},
        },
      }),
      200,
    );
  });

  test(
    'finds a new build of the same display version for this channel',
    () async {
      final service = AppUpdateService(
        installed: installed,
        platform: 'android',
        manifestUrl: source,
        httpClient: publish(android),
      );
      final result = await service.check();
      expect(result.status, AppUpdateStatus.available);
      expect(result.latest?.label, '1.2.0+42');
      expect(result.releasePage.toString(), android['release_url']);
    },
  );

  test('an equal or older build is already current', () async {
    for (final build in [40, 41]) {
      final result = await AppUpdateService(
        installed: installed,
        platform: 'android',
        manifestUrl: source,
        httpClient: publish({...android, 'build_number': build}),
      ).check();
      expect(result.status, AppUpdateStatus.current);
      expect(result.releasePage, isNull);
    }
  });

  test('ignores releases for other platforms or channels', () async {
    for (final (platform, channel) in [
      ('ios', 'stable'),
      ('android', 'beta'),
    ]) {
      final result = await AppUpdateService(
        installed: installed,
        platform: platform,
        channel: channel,
        manifestUrl: source,
        httpClient: publish(android),
      ).check();
      expect(result.status, AppUpdateStatus.noRelease);
    }
  });

  test('distinguishes absent configuration from a failed check', () async {
    final unconfigured = await const AppUpdateService(
      installed: installed,
      platform: 'android',
    ).check();
    expect(unconfigured.status, AppUpdateStatus.unconfigured);

    final badSource = await AppUpdateService(
      installed: installed,
      platform: 'android',
      manifestUrl: source,
      httpClient: MockClient((_) async => http.Response('Unavailable', 503)),
    ).check();
    expect(badSource.status, AppUpdateStatus.failed);

    final badRelease = await AppUpdateService(
      installed: installed,
      platform: 'android',
      manifestUrl: source,
      httpClient: publish({
        ...android,
        'release_url': 'http://example.com/apk',
      }),
    ).check();
    expect(badRelease.status, AppUpdateStatus.failed);
  });

  test('follows HTTPS redirects and rejects a downgrade to HTTP', () async {
    for (final scheme in ['https', 'http']) {
      final visited = <Uri>[];
      final result = await AppUpdateService(
        installed: installed,
        platform: 'android',
        manifestUrl: source,
        httpClient: MockClient((request) async {
          visited.add(request.url);
          expect(request.followRedirects, isFalse);
          if (request.url.toString() == source) {
            return http.Response(
              '',
              302,
              headers: {'location': '$scheme://cdn.example/updates.json'},
            );
          }
          return http.Response(
            jsonEncode({
              'channels': {
                'stable': {'android': android},
              },
            }),
            200,
          );
        }),
      ).check();
      expect(visited, hasLength(scheme == 'https' ? 2 : 1));
      expect(
        result.status,
        scheme == 'https' ? AppUpdateStatus.available : AppUpdateStatus.failed,
      );
    }
  });
}
