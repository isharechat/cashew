import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/domain/category_icon_catalog.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/ledgers/category_manage_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/golden_fonts.dart';

Uint8List _samplePngBytes({int width = 200, int height = 140}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgba(
        x,
        y,
        (x * 255 ~/ width),
        (y * 255 ~/ height),
        220,
        255,
      );
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> _captureScreenshot(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String outPath,
) async {
  final file = File(outPath);
  file.parent.createSync(recursive: true);
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  file.writeAsBytesSync(byteData!.buffer.asUint8List());
}

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const dailyLedgerId = 'cccccccc-0000-4000-8000-000000000001';
  const serverUrl = 'https://sync.example.com';

  setUpAll(() async {
    await loadGoldenFonts();
  });

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Future<CashewAppController> createController({
    String role = 'owner',
  }) async {
    final db = CashewDatabase.inMemory();
    final sessionRepo = SessionStorageRepository(db);
    const ledger = LedgerDto(
      id: dailyLedgerId,
      name: '日常账本',
      ledgerType: 'daily',
      coverKey: 'cover_electric_blue',
      isInitial: true,
      ledgerVersion: '1',
      contentEpoch: '1',
      createdAt: '2026-02-23T15:42:00+08:00',
      updatedAt: '2026-02-23T15:42:00+08:00',
      deletedAt: null,
    );
    final member = LedgerMemberDto(
      ledgerId: dailyLedgerId,
      userId: userId,
      nickname: '钱小满',
      role: role,
      status: 'active',
      membershipEpoch: '1',
      hiddenAt: null,
      joinedAt: '2026-01-01T00:00:00+08:00',
    );
    const ts = '2026-01-01T00:00:00+08:00';
    CategoryDto cat(
      String id,
      String kind,
      String? parentId,
      String name,
      String icon,
      int sort,
      String seq,
    ) => CategoryDto(
      id: id,
      ledgerId: dailyLedgerId,
      kind: kind,
      parentId: parentId,
      name: name,
      icon: icon,
      sort: sort,
      archivedAt: null,
      createdAt: ts,
      updatedAt: ts,
      deletedAt: null,
      lastSeq: seq,
    );

    const foodId = '33333333-3333-4333-8333-000000000001';
    const shopId = '33333333-3333-4333-8333-000000000002';
    const transId = '33333333-3333-4333-8333-000000000003';
    const houseId = '33333333-3333-4333-8333-000000000004';
    const medId = '33333333-3333-4333-8333-000000000005';
    const entId = '33333333-3333-4333-8333-000000000006';
    const commId = '33333333-3333-4333-8333-000000000007';
    const salaryId = '33333333-3333-4333-8333-000000000008';

    await sessionRepo.saveAuthenticatedBootstrap(
      session: const PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: serverUrl,
        email: 'owner@cashew.local',
        nickname: '钱小满',
        isAdmin: false,
        userCreatedAt: ts,
        syncEpoch: '1',
        authEpoch: '1',
        protocolVersion: 1,
        minimumClientVersion: '1.0.0',
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      ),
      ledgers: [LedgerSummaryDto(ledger: ledger, membership: member)],
      categoriesByLedger: {
        dailyLedgerId: [
          cat(foodId, 'expense', null, '餐饮', 'food_dining', 0, '1'),
          cat('44444444-4444-4444-8444-000000000001', 'expense', foodId, '早餐', 'food_breakfast', 0, '2'),
          cat('44444444-4444-4444-8444-000000000002', 'expense', foodId, '午餐', 'food_lunch', 1, '3'),
          cat('44444444-4444-4444-8444-000000000003', 'expense', foodId, '晚餐', 'food_dinner', 2, '4'),
          cat('44444444-4444-4444-8444-000000000004', 'expense', foodId, '夜宵', 'food_supper', 3, '5'),
          cat('44444444-4444-4444-8444-000000000005', 'expense', foodId, '买菜', 'food_grocery', 4, '6'),
          cat(shopId, 'expense', null, '购物', 'shopping', 1, '7'),
          cat('44444444-4444-4444-8444-000000000006', 'expense', shopId, '日用', 'shopping_daily', 0, '8'),
          cat(transId, 'expense', null, '交通', 'transport', 2, '9'),
          cat('44444444-4444-4444-8444-000000000007', 'expense', transId, '地铁', 'transport_metro', 0, '10'),
          cat(houseId, 'expense', null, '住房', 'housing', 3, '11'),
          cat('44444444-4444-4444-8444-000000000008', 'expense', houseId, '房租', 'housing', 0, '12'),
          cat(medId, 'expense', null, '医疗', 'medical', 4, '13'),
          cat('44444444-4444-4444-8444-000000000009', 'expense', medId, '药品', 'medical_pharmacy', 0, '14'),
          cat(entId, 'expense', null, '娱乐', 'entertainment', 5, '15'),
          cat('44444444-4444-4444-8444-000000000010', 'expense', entId, '影音', 'entertainment_media', 0, '16'),
          cat(commId, 'expense', null, '通讯', 'communication', 6, '17'),
          cat(salaryId, 'income', null, '工资', 'salary', 0, '18'),
          cat('44444444-4444-4444-8444-000000000011', 'income', salaryId, '月薪', 'salary', 0, '19'),
          cat('44444444-4444-4444-8444-000000000012', 'income', salaryId, '奖金', 'salary_bonus', 1, '20'),
        ],
      },
    );

    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(
        httpClient: MockClient((_) async => jsonResponse({}, 500)),
      ),
    );
    await ctrl.initialize();
    addTearDown(db.close);
    return ctrl;
  }

  group('CategoryIconCatalog custom icon codec', () {
    test('encodes arbitrary image into square 128x128 Data URI and decodes cleanly', () {
      final raw = _samplePngBytes(width: 240, height: 120);
      final dataUri = CategoryIconCatalog.encodeCustomIconBytes(raw);

      expect(CategoryIconCatalog.isCustomImageIcon(dataUri), isTrue);
      expect(dataUri.length, lessThanOrEqualTo(CategoryIconCatalog.maxCustomIconDataUriLength));

      final decodedBytes = CategoryIconCatalog.decodeCustomImageIcon(dataUri);
      expect(decodedBytes, isNotNull);
      final decodedImg = img.decodeImage(decodedBytes!);
      expect(decodedImg, isNotNull);
      expect(decodedImg!.width, 128);
      expect(decodedImg.height, 128);
      expect(CategoryIconCatalog.customIconSizeLabel(dataUri), contains('KB'));
    });

    test('rejects invalid image bytes and malformed Data URIs', () {
      expect(
        () => CategoryIconCatalog.encodeCustomIconBytes(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<FormatException>()),
      );
      expect(CategoryIconCatalog.isCustomImageIcon('data:image/svg+xml;base64,abc'), isFalse);
      expect(CategoryIconCatalog.decodeCustomImageIcon('not_a_data_uri'), isNull);
    });
  });

  group('CategoryRepository custom icon persistence', () {
    test('persists and updates custom Data URI icon offline and rejects invalid Data URIs', () async {
      final ctrl = await createController();
      final dataUri = CategoryIconCatalog.encodeCustomIconBytes(_samplePngBytes());

      final created = await ctrl.createCategoryOffline(
        ledgerId: dailyLedgerId,
        kind: 'expense',
        name: '宠物',
        icon: dataUri,
        sort: 9,
      );
      expect(created.icon, dataUri);
      expect(ctrl.categories.any((c) => c.id == created.id && c.icon == dataUri), isTrue);

      await expectLater(
        () => ctrl.createCategoryOffline(
          ledgerId: dailyLedgerId,
          kind: 'expense',
          name: '非法图标',
          icon: 'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=',
        ),
        throwsA(isA<CategoryStorageException>()),
      );
    });
  });

  group('CashewCategoryManageScreen redesign UI & flows', () {
    testWidgets('renders Light & Dark screenshots matching Figma 28 / 28D and supports full CRUD + custom upload', (
      tester,
    ) async {
      final ctrl = await createController();
      final boundaryKey = GlobalKey();
      final uploadedBytes = _samplePngBytes();

      Future<void> pump(ThemeData theme, {Size size = const Size(390, 844), double textScale = 1.0}) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: RepaintBoundary(key: boundaryKey, child: child!),
            ),
            home: CashewCategoryManageScreen(
              controller: ctrl,
              ledgerId: dailyLedgerId,
              onPickIconImage: (ImageSource source) async => uploadedBytes,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      // 1) Light screenshot (390x844)
      await pump(CashewTheme.light());
      expect(find.text('餐饮'), findsOneWidget);
      expect(find.text('早餐'), findsOneWidget);
      expect(find.text('买菜'), findsOneWidget);
      expect(find.text('添加子类'), findsOneWidget);
      expect(find.text('添加分类'), findsOneWidget);
      await _captureScreenshot(
        tester,
        boundaryKey,
        '../.scratch/category-redesign/flutter-actual-light.png',
      );

      // 2) Dark screenshot (390x844)
      await pump(CashewTheme.dark());
      await _captureScreenshot(
        tester,
        boundaryKey,
        '../.scratch/category-redesign/flutter-actual-dark.png',
      );

      // 3) Back to Light: test add level-2 subcategory via "+ 添加子类" with built-in icon
      await pump(CashewTheme.light());
      await tester.tap(find.text('添加子类'));
      await tester.pumpAndSettle();
      expect(find.text('添加二级分类'), findsOneWidget);
      expect(find.text('上级分类：餐饮'), findsOneWidget);
      await _captureScreenshot(
        tester,
        boundaryKey,
        '../.scratch/category-redesign/flutter-actual-28A-builtin.png',
      );

      await tester.enterText(
        find.byKey(const Key('category_editor_name_field')),
        '下午茶',
      );
      await tester.tap(find.byKey(const Key('category_icon_option_food_coffee')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('category_editor_save')));
      await tester.pumpAndSettle();
      expect(find.text('下午茶'), findsOneWidget);

      // 4) Add level-1 category with custom uploaded icon
      await tester.tap(find.byKey(const Key('category_add_root_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('category_editor_name_field')),
        '宠物开销',
      );
      await tester.tap(find.byKey(const Key('category_icon_tab_custom')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('category_icon_pick_gallery')));
      await tester.pumpAndSettle();
      // Wait for async MemoryImage decode in widget test so screenshot renders actual pixels.
      await tester.runAsync(() async {
        final images = find.byType(Image).evaluate();
        for (final el in images) {
          final widget = el.widget as Image;
          await precacheImage(widget.image, el);
        }
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('category_custom_preview_large')), findsOneWidget);
      expect(find.byKey(const Key('category_custom_size_label')), findsOneWidget);
      await _captureScreenshot(
        tester,
        boundaryKey,
        '../.scratch/category-redesign/flutter-actual-28B-upload.png',
      );

      await tester.tap(find.byKey(const Key('category_editor_save')));
      await tester.pumpAndSettle();
      expect(
        ctrl.categories.any(
          (c) =>
              c.name == '宠物开销' &&
              CategoryIconCatalog.isCustomImageIcon(c.icon),
        ),
        isTrue,
      );

      // 5) Open primary action sheet via (⋮)
      await tester.tap(find.byKey(const Key('category_actions_餐饮')));
      await tester.pumpAndSettle();
      expect(find.text('编辑分类'), findsOneWidget);
      expect(find.text('添加二级分类'), findsOneWidget);
      expect(find.text('归档分类'), findsOneWidget);
      expect(find.text('删除分类'), findsOneWidget);
      await _captureScreenshot(
        tester,
        boundaryKey,
        '../.scratch/category-redesign/flutter-actual-28C-menu.png',
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 6) Switch to 收入 tab
      await tester.tap(find.byKey(const Key('category_kind_income')));
      await tester.pumpAndSettle();
      expect(find.text('工资'), findsOneWidget);
      expect(find.text('月薪'), findsOneWidget);
      expect(find.text('奖金'), findsOneWidget);

      // 7) Multi-screen & font scale checks (360x800, 430x932, 1.35x text scale)
      for (final (size, scale) in const [
        (Size(360, 800), 1.0),
        (Size(390, 844), 1.35),
        (Size(430, 932), 1.0),
      ]) {
        await pump(CashewTheme.light(), size: size, textScale: scale);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
