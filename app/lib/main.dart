import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/network/app_update_service.dart';
import 'core/network/network.dart';
import 'core/storage/storage.dart';
import 'features/auth/cashew_app_controller.dart';
import 'features/shell/automatic_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final packageInfo = await PackageInfo.fromPlatform();
  final installedVersion = InstalledAppVersion(
    version: packageInfo.version,
    buildNumber: packageInfo.buildNumber,
  );
  final appUpdates = AppUpdateService(
    installed: installedVersion,
    platform: Platform.operatingSystem,
    manifestUrl: const String.fromEnvironment('CASHEW_UPDATE_MANIFEST_URL'),
    channel: const String.fromEnvironment(
      'CASHEW_UPDATE_CHANNEL',
      defaultValue: 'stable',
    ),
  );
  final docsDir = await getApplicationDocumentsDirectory();
  final dbFile = File(p.join(docsDir.path, 'cashew_local.sqlite'));
  final database = CashewDatabase.openFileInBackground(dbFile);
  final controller = CashewAppController(
    database: database,
    apiClient: CashewApiClient(clientVersion: installedVersion.version),
    appUpdates: appUpdates,
    tokenStore: FlutterSecureTokenStore(),
  );
  await controller.initialize();
  runApp(
    AutomaticSync(
      controller: controller,
      child: CashewApp(controller: controller),
    ),
  );
}
