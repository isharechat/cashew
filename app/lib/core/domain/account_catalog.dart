/// Canonical 2-group account sub-type & bank/platform icon dictionary.
///
/// Strictly aligned with:
/// - `docs/design.md` §5.3
/// - `docs/contracts/openapi.yaml` (`AccountGroup`, `AccountSubType`)
/// - Figma `cashew原型图` Screens `03`, `20`, `21`, `22` (retaining only the
///   4 fund sub-types and 7 credit sub-types; excluding v1 out-of-scope `添加分期`
///   and removed sub-types/groups).
class AccountGroupSpec {
  const AccountGroupSpec({required this.key, required this.label});

  final String key;
  final String label;
}

class AccountSubTypeSpec {
  const AccountSubTypeSpec({
    required this.key,
    required this.groupKey,
    required this.label,
    required this.defaultIconKey,
    required this.brandColorHex,
    this.requiresBankPicker = false,
  });

  final String key;
  final String groupKey;
  final String label;
  final String defaultIconKey;
  final int brandColorHex;
  final bool requiresBankPicker;
}

class BankIconSpec {
  const BankIconSpec({
    required this.iconKey,
    required this.label,
    required this.brandColorHex,
    required this.shortBadge,
  });

  final String iconKey;
  final String label;
  final int brandColorHex;
  final String shortBadge;
}

abstract final class AccountCatalog {
  static const String groupFund = 'fund';
  static const String groupCredit = 'credit';

  static const List<AccountGroupSpec> groups = [
    AccountGroupSpec(key: groupFund, label: '资金账户'),
    AccountGroupSpec(key: groupCredit, label: '信用卡账户'),
  ];

  static const List<AccountSubTypeSpec> allSubTypes = [
    // Fund (4 items)
    AccountSubTypeSpec(
      key: 'cash',
      groupKey: groupFund,
      label: '现金',
      defaultIconKey: 'cash',
      brandColorHex: 0xFF5D6BFF,
    ),
    AccountSubTypeSpec(
      key: 'wechat',
      groupKey: groupFund,
      label: '微信',
      defaultIconKey: 'wechat',
      brandColorHex: 0xFF07C160,
    ),
    AccountSubTypeSpec(
      key: 'alipay',
      groupKey: groupFund,
      label: '支付宝',
      defaultIconKey: 'alipay',
      brandColorHex: 0xFF1677FF,
    ),
    AccountSubTypeSpec(
      key: 'bank_card',
      groupKey: groupFund,
      label: '银行卡',
      defaultIconKey: 'bank_cmb',
      brandColorHex: 0xFF0088FF,
      requiresBankPicker: true,
    ),

    // Credit (7 items)
    AccountSubTypeSpec(
      key: 'credit_card',
      groupKey: groupCredit,
      label: '信用卡',
      defaultIconKey: 'bank_cmb',
      brandColorHex: 0xFFFF6B2B,
      requiresBankPicker: true,
    ),
    AccountSubTypeSpec(
      key: 'huabei',
      groupKey: groupCredit,
      label: '花呗',
      defaultIconKey: 'huabei',
      brandColorHex: 0xFF1677FF,
    ),
    AccountSubTypeSpec(
      key: 'jiebei',
      groupKey: groupCredit,
      label: '借呗',
      defaultIconKey: 'jiebei',
      brandColorHex: 0xFF0088FF,
    ),
    AccountSubTypeSpec(
      key: 'jd_baitiao',
      groupKey: groupCredit,
      label: '京东白条',
      defaultIconKey: 'jd_baitiao',
      brandColorHex: 0xFFE1251B,
    ),
    AccountSubTypeSpec(
      key: 'meituan_yuefu',
      groupKey: groupCredit,
      label: '美团月付',
      defaultIconKey: 'meituan_yuefu',
      brandColorHex: 0xFFFACC15,
    ),
    AccountSubTypeSpec(
      key: 'douyin_yuefu',
      groupKey: groupCredit,
      label: '抖音月付',
      defaultIconKey: 'douyin_yuefu',
      brandColorHex: 0xFF14D3C8,
    ),
    AccountSubTypeSpec(
      key: 'wechat_fenfu',
      groupKey: groupCredit,
      label: '微信分付',
      defaultIconKey: 'wechat_fenfu',
      brandColorHex: 0xFF07C160,
    ),
  ];

  /// Preset bank icons from Figma Screen 21 (+ CITIC seen in Screen 03).
  static const List<BankIconSpec> bankIcons = [
    BankIconSpec(
      iconKey: 'bank_boc',
      label: '中国银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '中',
    ),
    BankIconSpec(
      iconKey: 'bank_cmb',
      label: '招商银行',
      brandColorHex: 0xFFD92128,
      shortBadge: '招',
    ),
    BankIconSpec(
      iconKey: 'bank_icbc',
      label: '工商银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '工',
    ),
    BankIconSpec(
      iconKey: 'bank_abc',
      label: '农业银行',
      brandColorHex: 0xFF008B6B,
      shortBadge: '农',
    ),
    BankIconSpec(
      iconKey: 'bank_ccb',
      label: '建设银行',
      brandColorHex: 0xFF004B97,
      shortBadge: '建',
    ),
    BankIconSpec(
      iconKey: 'bank_bocom',
      label: '交通银行',
      brandColorHex: 0xFF1D2C7C,
      shortBadge: '交',
    ),
    BankIconSpec(
      iconKey: 'bank_spdb',
      label: '浦发银行',
      brandColorHex: 0xFF003B8E,
      shortBadge: '浦',
    ),
    BankIconSpec(
      iconKey: 'bank_cgb',
      label: '广发银行',
      brandColorHex: 0xFFD91E2A,
      shortBadge: '广',
    ),
    BankIconSpec(
      iconKey: 'bank_psbc',
      label: '邮政储蓄银行',
      brandColorHex: 0xFF007A4D,
      shortBadge: '邮',
    ),
    BankIconSpec(
      iconKey: 'bank_rcu',
      label: '农村信用社',
      brandColorHex: 0xFF009944,
      shortBadge: '农信',
    ),
    BankIconSpec(
      iconKey: 'bank_citic',
      label: '中信银行',
      brandColorHex: 0xFFD92128,
      shortBadge: '中信',
    ),
  ];

  static List<AccountSubTypeSpec> subTypesForGroup(String groupKey) {
    return allSubTypes
        .where((item) => item.groupKey == groupKey)
        .toList(growable: false);
  }

  static AccountSubTypeSpec? findSubType(String subTypeKey) {
    for (final item in allSubTypes) {
      if (item.key == subTypeKey) return item;
    }
    return null;
  }

  static BankIconSpec? findBankIcon(String iconKey) {
    for (final bank in bankIcons) {
      if (bank.iconKey == iconKey) return bank;
    }
    return null;
  }

  static List<BankIconSpec> searchBanks(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return bankIcons;
    return bankIcons
        .where(
          (b) =>
              b.label.toLowerCase().contains(normalized) ||
              b.iconKey.toLowerCase().contains(normalized),
        )
        .toList(growable: false);
  }

  static String groupLabel(String groupKey) {
    for (final g in groups) {
      if (g.key == groupKey) return g.label;
    }
    return groupKey;
  }

  static String iconDisplayLabel(String iconKey, String fallbackSubType) {
    final bank = findBankIcon(iconKey);
    if (bank != null) return bank.label;
    final sub = findSubType(fallbackSubType);
    if (sub != null) return sub.label;
    return iconKey;
  }

  static int iconBrandColorHex(String iconKey, String fallbackSubType) {
    final bank = findBankIcon(iconKey);
    if (bank != null) return bank.brandColorHex;
    final sub = findSubType(fallbackSubType);
    if (sub != null) return sub.brandColorHex;
    return 0xFF005CE6;
  }
}
