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
    required this.category,
    this.pinyin = '',
  });

  final String iconKey;
  final String label;
  final int brandColorHex;
  final String shortBadge;

  /// 国内银行分类（国有大型商业银行 / 全国性股份制银行 / 城市商业银行 /
  /// 农村金融机构 / 民营银行 / 其他），用于图标选择列表分组。
  final String category;

  /// 检索用拼音（无音调），便于输入拼音或英文缩写定位银行。
  final String pinyin;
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

  static const String bankCategoryState = '国有大型商业银行';
  static const String bankCategoryJointStock = '全国性股份制银行';
  static const String bankCategoryCity = '城市商业银行';
  static const String bankCategoryRural = '农村金融机构';
  static const String bankCategoryPrivate = '民营银行';
  static const String bankCategoryOther = '其他';

  static const List<String> bankCategories = [
    bankCategoryState,
    bankCategoryJointStock,
    bankCategoryCity,
    bankCategoryRural,
    bankCategoryPrivate,
    bankCategoryOther,
  ];

  /// 预置银行图标库（覆盖国内主流银行，Figma Screen 21 的 11 个图标保留不变）。
  static const List<BankIconSpec> bankIcons = [
    // 国有大型商业银行
    BankIconSpec(
      iconKey: 'bank_icbc',
      label: '工商银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '工',
      category: bankCategoryState,
      pinyin: 'gongshangyinhang gs',
    ),
    BankIconSpec(
      iconKey: 'bank_abc',
      label: '农业银行',
      brandColorHex: 0xFF008B6B,
      shortBadge: '农',
      category: bankCategoryState,
      pinyin: 'nongyeyinhang ny',
    ),
    BankIconSpec(
      iconKey: 'bank_boc',
      label: '中国银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '中',
      category: bankCategoryState,
      pinyin: 'zhongguoyinhang zg',
    ),
    BankIconSpec(
      iconKey: 'bank_ccb',
      label: '建设银行',
      brandColorHex: 0xFF004B97,
      shortBadge: '建',
      category: bankCategoryState,
      pinyin: 'jiansheyinhang js',
    ),
    BankIconSpec(
      iconKey: 'bank_bocom',
      label: '交通银行',
      brandColorHex: 0xFF1D2C7C,
      shortBadge: '交',
      category: bankCategoryState,
      pinyin: 'jiaotongyinhang jt',
    ),
    BankIconSpec(
      iconKey: 'bank_psbc',
      label: '邮政储蓄银行',
      brandColorHex: 0xFF007A4D,
      shortBadge: '邮',
      category: bankCategoryState,
      pinyin: 'youzhengchuxuyinhang yz',
    ),

    // 全国性股份制银行
    BankIconSpec(
      iconKey: 'bank_cmb',
      label: '招商银行',
      brandColorHex: 0xFFD92128,
      shortBadge: '招',
      category: bankCategoryJointStock,
      pinyin: 'zhaoshangyinhang zs',
    ),
    BankIconSpec(
      iconKey: 'bank_citic',
      label: '中信银行',
      brandColorHex: 0xFFD92128,
      shortBadge: '中信',
      category: bankCategoryJointStock,
      pinyin: 'zhongxinyinhang zx',
    ),
    BankIconSpec(
      iconKey: 'bank_ceb',
      label: '光大银行',
      brandColorHex: 0xFF9E1F63,
      shortBadge: '光大',
      category: bankCategoryJointStock,
      pinyin: 'guangdayinhang gd',
    ),
    BankIconSpec(
      iconKey: 'bank_hxb',
      label: '华夏银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '华夏',
      category: bankCategoryJointStock,
      pinyin: 'huaxiayinhang hx',
    ),
    BankIconSpec(
      iconKey: 'bank_cmbc',
      label: '民生银行',
      brandColorHex: 0xFF0072BC,
      shortBadge: '民生',
      category: bankCategoryJointStock,
      pinyin: 'minshengyinhang ms',
    ),
    BankIconSpec(
      iconKey: 'bank_cgb',
      label: '广发银行',
      brandColorHex: 0xFFD91E2A,
      shortBadge: '广',
      category: bankCategoryJointStock,
      pinyin: 'guangfayinhang gf',
    ),
    BankIconSpec(
      iconKey: 'bank_pab',
      label: '平安银行',
      brandColorHex: 0xFFF36C21,
      shortBadge: '平安',
      category: bankCategoryJointStock,
      pinyin: 'pinganyinhang pa',
    ),
    BankIconSpec(
      iconKey: 'bank_cib',
      label: '兴业银行',
      brandColorHex: 0xFF005BAA,
      shortBadge: '兴业',
      category: bankCategoryJointStock,
      pinyin: 'xingyeyinhang xy',
    ),
    BankIconSpec(
      iconKey: 'bank_spdb',
      label: '浦发银行',
      brandColorHex: 0xFF003B8E,
      shortBadge: '浦',
      category: bankCategoryJointStock,
      pinyin: 'pufayinhang pf',
    ),
    BankIconSpec(
      iconKey: 'bank_czb',
      label: '浙商银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '浙商',
      category: bankCategoryJointStock,
      pinyin: 'zheshangyinhang zs',
    ),
    BankIconSpec(
      iconKey: 'bank_hfb',
      label: '恒丰银行',
      brandColorHex: 0xFFB02A30,
      shortBadge: '恒丰',
      category: bankCategoryJointStock,
      pinyin: 'hengfengyinhang hf',
    ),
    BankIconSpec(
      iconKey: 'bank_cbhb',
      label: '渤海银行',
      brandColorHex: 0xFF005B94,
      shortBadge: '渤海',
      category: bankCategoryJointStock,
      pinyin: 'bohaiyinhang bh',
    ),

    // 城市商业银行
    BankIconSpec(
      iconKey: 'bank_bob',
      label: '北京银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '京',
      category: bankCategoryCity,
      pinyin: 'beijingyinhang bj',
    ),
    BankIconSpec(
      iconKey: 'bank_bos',
      label: '上海银行',
      brandColorHex: 0xFF0066B3,
      shortBadge: '沪',
      category: bankCategoryCity,
      pinyin: 'shanghaiyinhang sh',
    ),
    BankIconSpec(
      iconKey: 'bank_jsb',
      label: '江苏银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '苏',
      category: bankCategoryCity,
      pinyin: 'jiangsuyinhang js',
    ),
    BankIconSpec(
      iconKey: 'bank_njb',
      label: '南京银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '宁',
      category: bankCategoryCity,
      pinyin: 'nanjingyinhang nj',
    ),
    BankIconSpec(
      iconKey: 'bank_nbb',
      label: '宁波银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '甬',
      category: bankCategoryCity,
      pinyin: 'ningboyinhang nb',
    ),
    BankIconSpec(
      iconKey: 'bank_hzb',
      label: '杭州银行',
      brandColorHex: 0xFF0066B3,
      shortBadge: '杭',
      category: bankCategoryCity,
      pinyin: 'hangzhouyinhang hz',
    ),
    BankIconSpec(
      iconKey: 'bank_hsb',
      label: '徽商银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '徽',
      category: bankCategoryCity,
      pinyin: 'huishangyinhang hs',
    ),
    BankIconSpec(
      iconKey: 'bank_csb',
      label: '长沙银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '湘',
      category: bankCategoryCity,
      pinyin: 'changshayinhang cs',
    ),
    BankIconSpec(
      iconKey: 'bank_cdb',
      label: '成都银行',
      brandColorHex: 0xFF0066B3,
      shortBadge: '蓉',
      category: bankCategoryCity,
      pinyin: 'chengduyinhang cd',
    ),
    BankIconSpec(
      iconKey: 'bank_cqb',
      label: '重庆银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '渝',
      category: bankCategoryCity,
      pinyin: 'chongqingyinhang cq',
    ),
    BankIconSpec(
      iconKey: 'bank_qdb',
      label: '青岛银行',
      brandColorHex: 0xFF0066B3,
      shortBadge: '青',
      category: bankCategoryCity,
      pinyin: 'qingdaoyinhang qd',
    ),
    BankIconSpec(
      iconKey: 'bank_zzb',
      label: '郑州银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '郑',
      category: bankCategoryCity,
      pinyin: 'zhengzhouyinhang zz',
    ),
    BankIconSpec(
      iconKey: 'bank_szb',
      label: '苏州银行',
      brandColorHex: 0xFF0066B3,
      shortBadge: '苏州',
      category: bankCategoryCity,
      pinyin: 'suzhouyinhang sz',
    ),
    BankIconSpec(
      iconKey: 'bank_xab',
      label: '西安银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '西安',
      category: bankCategoryCity,
      pinyin: 'xianyinhang xa',
    ),
    BankIconSpec(
      iconKey: 'bank_tjb',
      label: '天津银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '津',
      category: bankCategoryCity,
      pinyin: 'tianjinyinhang tj',
    ),
    BankIconSpec(
      iconKey: 'bank_gyb',
      label: '贵阳银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '贵阳',
      category: bankCategoryCity,
      pinyin: 'guiyangyinhang gy',
    ),
    BankIconSpec(
      iconKey: 'bank_sjb',
      label: '盛京银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '盛京',
      category: bankCategoryCity,
      pinyin: 'shengjingyinhang sj',
    ),
    BankIconSpec(
      iconKey: 'bank_hrbb',
      label: '哈尔滨银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '哈',
      category: bankCategoryCity,
      pinyin: 'haerbinyinhang heb',
    ),
    BankIconSpec(
      iconKey: 'bank_dlb',
      label: '大连银行',
      brandColorHex: 0xFFC8102E,
      shortBadge: '大连',
      category: bankCategoryCity,
      pinyin: 'dalianyinhang dl',
    ),
    BankIconSpec(
      iconKey: 'bank_zyb',
      label: '中原银行',
      brandColorHex: 0xFF005BAC,
      shortBadge: '中原',
      category: bankCategoryCity,
      pinyin: 'zhongyuanyinhang zy',
    ),

    // 农村金融机构
    BankIconSpec(
      iconKey: 'bank_rcu',
      label: '农村信用社',
      brandColorHex: 0xFF009944,
      shortBadge: '农信',
      category: bankCategoryRural,
      pinyin: 'nongcunxinyongshe ncxys',
    ),
    BankIconSpec(
      iconKey: 'bank_rcb',
      label: '农村商业银行',
      brandColorHex: 0xFF009944,
      shortBadge: '农商',
      category: bankCategoryRural,
      pinyin: 'nongcunshangyeyinhang ncsyyh',
    ),

    // 民营银行
    BankIconSpec(
      iconKey: 'bank_webank',
      label: '微众银行',
      brandColorHex: 0xFF0066F0,
      shortBadge: '微众',
      category: bankCategoryPrivate,
      pinyin: 'weizhongyinhang wz',
    ),
    BankIconSpec(
      iconKey: 'bank_mybank',
      label: '网商银行',
      brandColorHex: 0xFF1677FF,
      shortBadge: '网商',
      category: bankCategoryPrivate,
      pinyin: 'wangshangyinhang ws',
    ),
    BankIconSpec(
      iconKey: 'bank_xwbank',
      label: '新网银行',
      brandColorHex: 0xFFF36C21,
      shortBadge: '新网',
      category: bankCategoryPrivate,
      pinyin: 'xinwangyinhang xw',
    ),

    // 其他
    BankIconSpec(
      iconKey: 'bank_other',
      label: '其他银行',
      brandColorHex: 0xFF526277,
      shortBadge: '银',
      category: bankCategoryOther,
      pinyin: 'qitayinhang other',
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

  static List<BankIconSpec> banksInCategory(String category) {
    return bankIcons
        .where((b) => b.category == category)
        .toList(growable: false);
  }

  static List<BankIconSpec> searchBanks(String query) {
    final normalized = query.trim().toLowerCase().replaceAll(' ', '');
    if (normalized.isEmpty) return bankIcons;
    return bankIcons
        .where(
          (b) =>
              b.label.toLowerCase().contains(normalized) ||
              b.iconKey.toLowerCase().contains(normalized) ||
              b.shortBadge.toLowerCase().contains(normalized) ||
              b.pinyin.replaceAll(' ', '').contains(normalized),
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
