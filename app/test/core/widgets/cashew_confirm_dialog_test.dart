import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'CashewConfirmDialog renders all tones and returns confirm/cancel correctly (dark=$dark)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        bool? lastResult;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? CashewTheme.dark() : CashewTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        lastResult = await showCashewConfirmDialog(
                          context: ctx,
                          title: '删除账单',
                          message: '确认删除这笔账单？删除后账户余额与统计将立即重新计算。',
                          confirmLabel: '删除',
                          tone: CashewConfirmTone.destructive,
                        );
                      },
                      child: const Text('OPEN_DESTRUCTIVE'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        lastResult = await showCashewConfirmDialog(
                          context: ctx,
                          title: '归档分类',
                          message: '归档后不再参与记账。',
                          warningBanner: '将同时暂停关联周期任务',
                          confirmLabel: '归档',
                          tone: CashewConfirmTone.warning,
                          icon: Icons.archive_outlined,
                        );
                      },
                      child: const Text('OPEN_WARNING'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        lastResult = await showCashewConfirmDialog(
                          context: ctx,
                          title: '迁移账本',
                          message: '不可执行示例',
                          confirmLabel: '确认迁移',
                          tone: CashewConfirmTone.primary,
                          confirmEnabled: false,
                        );
                      },
                      child: const Text('OPEN_DISABLED'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // 1. Destructive -> cancel returns false
        await tester.tap(find.text('OPEN_DESTRUCTIVE'));
        await tester.pumpAndSettle();
        expect(find.byType(CashewConfirmDialog), findsOneWidget);
        expect(find.text('删除账单'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(lastResult, isFalse);

        // 2. Warning with banner -> confirm returns true
        await tester.tap(find.text('OPEN_WARNING'));
        await tester.pumpAndSettle();
        expect(find.text('将同时暂停关联周期任务'), findsOneWidget);
        await tester.tap(find.text('归档'));
        await tester.pumpAndSettle();
        expect(lastResult, isTrue);

        // 3. Disabled confirm does not close dialog on tap
        await tester.tap(find.text('OPEN_DISABLED'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('确认迁移'));
        await tester.pumpAndSettle();
        expect(find.byType(CashewConfirmDialog), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(lastResult, isFalse);
      },
    );
  }
}
