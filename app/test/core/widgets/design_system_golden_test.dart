import 'package:cashew_app/core/domain/money_format.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/widgets.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/auth/server_setup_auth_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/golden_fonts.dart';

void main() {
  setUpAll(() async {
    await loadGoldenFonts();
  });

  group('Ticket 03 Design System & Multi-Screen Fidelity', () {
    testWidgets('renders 390x844 Light AA Design System showcase golden', (
      tester,
    ) async {
      await _pumpShowcase(
        tester,
        theme: CashewTheme.light(),
        size: const Size(390, 844),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_03_design_system_light.png'),
      );
    });

    testWidgets('renders 390x844 Dark AA Design System showcase golden', (
      tester,
    ) async {
      await _pumpShowcase(
        tester,
        theme: CashewTheme.dark(),
        size: const Size(390, 844),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_03_design_system_dark.png'),
      );
    });

    testWidgets(
      'handles 360x800, 430x932, 1.35x text scaling, long Chinese names, max ¥999,999,999.99, and keyboard insets with zero overflow',
      (tester) async {
        final configs = <(Size, double, EdgeInsets)>[
          (const Size(360, 800), 1.0, EdgeInsets.zero),
          (const Size(390, 844), 1.35, EdgeInsets.zero),
          (const Size(430, 932), 1.0, const EdgeInsets.only(bottom: 300)),
        ];

        for (final (size, textScale, viewInsets) in configs) {
          await _pumpShowcase(
            tester,
            theme: CashewTheme.light(),
            size: size,
            textScaleFactor: textScale,
            ledgerTitle: '这是一个非常非常长的家庭日常共享开销账本名称测试',
            amountCent: CashewMoneyFormat.maxSingleAmountCent,
          );
          expect(tester.takeException(), isNull);

          // Also verify ServerSetupAuthScreen with keyboard inset & scaling
          final db = CashewDatabase.inMemory();
          final ctrl = CashewAppController(
            database: db,
            apiClient: CashewApiClient(
              httpClient: MockClient((_) async => http.Response('{}', 500)),
            ),
          );
          await ctrl.initialize();

          tester.view.physicalSize = size * 2.0;
          tester.view.devicePixelRatio = 2.0;
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                devicePixelRatio: 2.0,
                textScaler: TextScaler.linear(textScale),
                viewInsets: viewInsets,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CashewTheme.light(),
                home: ServerSetupAuthScreen(controller: ctrl),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await db.close();
        }
      },
    );
  });
}

Future<void> _pumpShowcase(
  WidgetTester tester, {
  required ThemeData theme,
  required Size size,
  double textScaleFactor = 1.0,
  String ledgerTitle = '日常账本',
  int amountCent = 4470993,
}) async {
  tester.view.physicalSize = size * 2.0;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        devicePixelRatio: 2.0,
        textScaler: TextScaler.linear(textScaleFactor),
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: _DesignSystemShowcasePage(
          ledgerTitle: ledgerTitle,
          amountCent: amountCent,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _DesignSystemShowcasePage extends StatelessWidget {
  const _DesignSystemShowcasePage({
    required this.ledgerTitle,
    required this.amountCent,
  });

  final String ledgerTitle;
  final int amountCent;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final urlController = TextEditingController(text: 'https://cashew.local');

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cashew · 钱小满 设计系统',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.pageTitle(color: colors.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '苹果电光蓝磨砂玻璃 · WCAG 2.2 AA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.caption(color: colors.ink2),
                    ),
                    const SizedBox(height: 12),
                    CashewHeroCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  ledgerTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: CashewTypography.captionMedium(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              CashewMoneyFormat.formatCents(amountCent),
                              style: CashewTypography.displaySpecimen(
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '最大边界：${CashewMoneyFormat.formatCents(CashewMoneyFormat.maxSingleAmountCent)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.numeric(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    CashewGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CashewInputField(
                            label: '自部署服务器地址',
                            controller: urlController,
                            hintText: '输入服务器地址...',
                            prefixIcon: Icons.dns_outlined,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: CashewPrimaryButton(
                                  label: '保存',
                                  onPressed: () {},
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: CashewSecondaryButton(
                                  label: '测试连接',
                                  onPressed: () {},
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              Text(
                                '支出 -¥68.99',
                                style: CashewTypography.numeric(
                                  fontSize: 13,
                                  color: colors.expense,
                                ),
                              ),
                              Text(
                                '收入 +¥12,000.00',
                                style: CashewTypography.numeric(
                                  fontSize: 13,
                                  color: colors.income,
                                ),
                              ),
                              Text(
                                '转账 ¥500.00',
                                style: CashewTypography.numeric(
                                  fontSize: 13,
                                  color: colors.transfer,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    CashewQianjiKeypad(
                      keyHeight: 40,
                      digitFontSize: 19,
                      onKeyTap: (_) {},
                      onSave: () {},
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 14,
                child: CashewFloatingDock(
                  activeTab: CashewDockTab.bill,
                  onSelectTab: (_) {},
                  onTapAdd: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
