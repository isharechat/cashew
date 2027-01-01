import 'package:cashew_app/core/domain/account_catalog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountCatalog', () {
    test(
      'contains exact 3 groups and 15 preset sub_types matching OpenAPI',
      () {
        expect(AccountCatalog.groups.map((g) => g.key).toList(), [
          'fund',
          'credit',
          'investment',
        ]);

        final fund = AccountCatalog.subTypesForGroup('fund');
        final credit = AccountCatalog.subTypesForGroup('credit');
        final investment = AccountCatalog.subTypesForGroup('investment');

        expect(fund.map((e) => e.key).toList(), [
          'cash',
          'wechat',
          'alipay',
          'bank_card',
        ]);
        expect(fund.map((e) => e.label).toList(), [
          '现金',
          '微信',
          '支付宝',
          '银行卡',
        ]);
        expect(credit.map((e) => e.key).toList(), [
          'credit_card',
          'huabei',
          'jiebei',
          'jd_baitiao',
          'meituan_yuefu',
          'douyin_yuefu',
          'wechat_fenfu',
        ]);
        expect(credit.map((e) => e.label).toList(), [
          '信用卡',
          '花呗',
          '借呗',
          '京东白条',
          '美团月付',
          '抖音月付',
          '微信分付',
        ]);
        expect(investment.map((e) => e.key).toList(), [
          'stock',
          'fund',
          'gold',
          'other_wealth',
        ]);
        expect(investment.map((e) => e.label).toList(), [
          '股票',
          '基金',
          '黄金',
          '其他理财',
        ]);
        for (final type in investment) {
          expect(type.requiresBankPicker, isTrue, reason: type.key);
        }
        expect(AccountCatalog.allSubTypes, hasLength(15));

        expect(
          AccountCatalog.findSubType('bank_card')?.requiresBankPicker,
          isTrue,
        );
        expect(
          AccountCatalog.findSubType('credit_card')?.requiresBankPicker,
          isTrue,
        );
        expect(
          AccountCatalog.findSubType('wechat')?.requiresBankPicker,
          isFalse,
        );
        expect(AccountCatalog.findSubType('transit_card'), isNull);
        expect(AccountCatalog.findSubType('yuebao'), isNull);
        expect(AccountCatalog.findSubType('other_fund'), isNull);
        expect(AccountCatalog.findSubType('other_credit'), isNull);
      },
    );

    test('contains searchable bank icon catalog matching Figma Screen 21', () {
      expect(AccountCatalog.bankIcons.length, greaterThanOrEqualTo(10));
      expect(
        AccountCatalog.bankIcons.map((b) => b.label),
        containsAll([
          '中国银行',
          '招商银行',
          '工商银行',
          '农业银行',
          '建设银行',
          '交通银行',
          '浦发银行',
          '广发银行',
          '邮政储蓄银行',
          '农村信用社',
        ]),
      );

      final matches = AccountCatalog.searchBanks('招商');
      expect(matches.map((b) => b.iconKey), contains('bank_cmb'));
    });

    test('covers mainstream domestic banks grouped by category and pinyin', () {
      expect(AccountCatalog.bankIcons.length, greaterThanOrEqualTo(40));
      expect(
        AccountCatalog.bankCategories,
        containsAll([
          '国有大型商业银行',
          '全国性股份制银行',
          '城市商业银行',
          '农村金融机构',
          '民营银行',
          '其他',
        ]),
      );
      for (final category in AccountCatalog.bankCategories) {
        expect(
          AccountCatalog.banksInCategory(category),
          isNotEmpty,
          reason: category,
        );
      }
      expect(
        AccountCatalog.bankIcons.map((b) => b.label),
        containsAll([
          '光大银行',
          '华夏银行',
          '民生银行',
          '平安银行',
          '兴业银行',
          '浙商银行',
          '恒丰银行',
          '渤海银行',
          '北京银行',
          '上海银行',
          '江苏银行',
          '宁波银行',
          '农村商业银行',
          '微众银行',
          '网商银行',
          '新网银行',
        ]),
      );
      expect(
        AccountCatalog.searchBanks('zs').map((b) => b.iconKey),
        containsAll(['bank_cmb', 'bank_czb']),
      );
      expect(AccountCatalog.searchBanks('民生').single.iconKey, 'bank_cmbc');
      expect(AccountCatalog.searchBanks('不存在').isEmpty, isTrue);
    });

    test('every catalog icon has a bundled asset', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final bank in AccountCatalog.bankIcons) {
        final data = await rootBundle.load(
          'assets/accounts/${bank.iconKey}.png',
        );
        expect(data.lengthInBytes, greaterThan(0), reason: bank.iconKey);
      }
      for (final type in AccountCatalog.allSubTypes) {
        final data = await rootBundle.load('assets/accounts/${type.key}.png');
        expect(data.lengthInBytes, greaterThan(0), reason: type.key);
      }
      for (final platform in AccountCatalog.platformIcons) {
        final data = await rootBundle.load(
          'assets/accounts/${platform.iconKey}.png',
        );
        expect(data.lengthInBytes, greaterThan(0), reason: platform.iconKey);
      }
    });

    test('investment platform picker filters by sub-type category', () {
      final stocks = AccountCatalog.platformsForSubType('stock');
      expect(
        stocks.map((p) => p.category).toSet(),
        {'券商'},
      );
      final funds = AccountCatalog.platformsForSubType('fund');
      expect(
        funds.map((p) => p.category).toSet(),
        {'基金平台', '券商'},
      );
      final gold = AccountCatalog.platformsForSubType('gold');
      expect(
        gold.map((p) => p.category).toSet(),
        {'黄金渠道'},
      );
      final wealth = AccountCatalog.platformsForSubType('other_wealth');
      expect(
        wealth.map((p) => p.category).toSet(),
        {'理财平台'},
      );
      expect(
        AccountCatalog.searchPlatforms('stock', '中信').single.iconKey,
        'platform_citic',
      );
      expect(AccountCatalog.searchPlatforms('stock', '不存在').isEmpty, isTrue);
    });
  });
}
