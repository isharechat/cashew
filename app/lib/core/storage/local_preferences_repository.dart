import 'package:material_ui/material_ui.dart';

import 'cashew_database.dart';

enum AppThemePreference {
  light('light', '浅色'),
  dark('dark', '深色'),
  system('system', '跟随系统');

  const AppThemePreference(this.storageKey, this.label);

  final String storageKey;
  final String label;

  ThemeMode get themeMode => switch (this) {
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
    AppThemePreference.system => ThemeMode.system,
  };

  static AppThemePreference fromStorage(String? value) {
    return values.firstWhere(
      (e) => e.storageKey == value,
      orElse: () => AppThemePreference.system,
    );
  }
}

enum BillViewMode {
  all('all', '全部'),
  month('month', '按月'),
  year('year', '按年');

  const BillViewMode(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static BillViewMode fromStorage(String? value) {
    return values.firstWhere(
      (e) => e.storageKey == value,
      orElse: () => BillViewMode.all,
    );
  }
}

/// Device-local UI preferences repository (docs/design.md §3.3 — never synced).
class LocalPreferencesRepository {
  LocalPreferencesRepository(this._db);

  final CashewDatabase _db;

  static const _kThemeMode = 'theme_mode';
  static const _kBillViewMode = 'bill_view_mode';
  static const _kSelectedLedgerId = 'selected_ledger_id';
  static const _kPrivacyMasked = 'privacy_masked';
  static const _kLastServerUrl = 'last_server_url';
  static const _kAssetCollapsePrefix = 'asset_group_collapsed_';

  Future<AppThemePreference> getThemeMode() async {
    return AppThemePreference.fromStorage(await _get(_kThemeMode));
  }

  Future<void> setThemeMode(AppThemePreference mode) {
    return _set(_kThemeMode, mode.storageKey);
  }

  Future<BillViewMode> getBillViewMode() async {
    return BillViewMode.fromStorage(await _get(_kBillViewMode));
  }

  Future<void> setBillViewMode(BillViewMode mode) {
    return _set(_kBillViewMode, mode.storageKey);
  }

  Future<String?> getSelectedLedgerId() => _get(_kSelectedLedgerId);

  Future<void> setSelectedLedgerId(String? ledgerId) {
    if (ledgerId == null || ledgerId.isEmpty) {
      return _delete(_kSelectedLedgerId);
    }
    return _set(_kSelectedLedgerId, ledgerId);
  }

  Future<bool> getPrivacyMasked() async {
    return (await _get(_kPrivacyMasked)) == 'true';
  }

  Future<void> setPrivacyMasked(bool masked) {
    return _set(_kPrivacyMasked, masked ? 'true' : 'false');
  }

  Future<bool> getAssetGroupCollapsed(String groupKey) async {
    return (await _get('$_kAssetCollapsePrefix$groupKey')) == 'true';
  }

  Future<void> setAssetGroupCollapsed(String groupKey, bool collapsed) {
    return _set(
      '$_kAssetCollapsePrefix$groupKey',
      collapsed ? 'true' : 'false',
    );
  }

  Future<String?> getLastServerUrl() => _get(_kLastServerUrl);

  Future<void> setLastServerUrl(String? url) {
    if (url == null || url.trim().isEmpty) {
      return _delete(_kLastServerUrl);
    }
    return _set(_kLastServerUrl, url.trim());
  }

  Future<String?> _get(String key) async {
    final row = await (_db.select(
      _db.localPreferences,
    )..where((t) => t.prefKey.equals(key))).getSingleOrNull();
    return row?.prefValue;
  }

  Future<void> _set(String key, String value) async {
    await _db
        .into(_db.localPreferences)
        .insertOnConflictUpdate(
          LocalPreferencesCompanion.insert(
            prefKey: key,
            prefValue: value,
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
  }

  Future<void> _delete(String key) async {
    await (_db.delete(
      _db.localPreferences,
    )..where((t) => t.prefKey.equals(key))).go();
  }
}
