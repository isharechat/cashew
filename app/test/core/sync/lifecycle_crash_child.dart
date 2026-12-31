import 'dart:io';

import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/sync/sync_engine.dart';

// The parent owns this test database and checks the rollback journal on restart.
Future<void> main(List<String> args) async {
  final db = CashewDatabase.openFile(File(args.single));
  final engine = SyncEngine(
    database: db,
    apiClient: CashewApiClient(),
    onBeforeAtomicCommitForTest: () async {
      stdout.writeln('before-commit');
      await stdout.flush();
      await stdin.first;
      throw StateError('Expected SIGKILL while the transaction was open');
    },
  );
  final result = await engine.syncNow();
  throw StateError('Commit hook was not reached: ${result.errorMessage}');
}
