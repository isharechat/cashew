import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

/// Descriptor for a curated built-in category icon selectable in the icon picker.
@immutable
class BuiltInCategoryIcon {
  const BuiltInCategoryIcon({
    required this.key,
    required this.label,
    required this.icon,
    this.kind = 'expense',
  });

  final String key;
  final String label;
  final IconData icon;

  /// Primary category kind affinity ('expense' or 'income') used to order tabs.
  final String kind;
}

/// Maps Cashew category icons & Chinese names to crisp built-in glyphs, and
/// encodes/decodes compact Base64 Data-URI custom uploaded category icons.
abstract final class CategoryIconCatalog {
  static const int maxCustomIconDataUriLength = 65536;
  static const int customIconTargetDimension = 128;

  static final RegExp _dataUriPattern = RegExp(
    r'^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$',
  );

  static final LinkedHashMap<String, Uint8List> _decodedCache =
      LinkedHashMap<String, Uint8List>();
  static const int _maxCacheEntries = 128;

  /// Curated built-in icon catalog covering expense & income presets and common
  /// level-2 subcategories (早餐/午餐/晚餐/夜宵/买菜/咖啡/零食/...).
  static const List<BuiltInCategoryIcon> builtInOptions = [
    // Expense — Dining & Food
    BuiltInCategoryIcon(
      key: 'food_dining',
      label: '餐饮',
      icon: Icons.restaurant_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_breakfast',
      label: '早餐',
      icon: Icons.bakery_dining_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_lunch',
      label: '午餐',
      icon: Icons.lunch_dining_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_dinner',
      label: '晚餐',
      icon: Icons.ramen_dining_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_supper',
      label: '夜宵',
      icon: Icons.kebab_dining_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_grocery',
      label: '买菜',
      icon: Icons.shopping_basket_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_coffee',
      label: '咖啡',
      icon: Icons.local_cafe_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_snacks',
      label: '零食',
      icon: Icons.cookie_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'food_delivery',
      label: '外卖',
      icon: Icons.delivery_dining_outlined,
      kind: 'expense',
    ),
    // Expense — Shopping & Daily
    BuiltInCategoryIcon(
      key: 'shopping',
      label: '购物',
      icon: Icons.shopping_bag_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'shopping_daily',
      label: '日用',
      icon: Icons.cleaning_services_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'shopping_clothing',
      label: '服饰',
      icon: Icons.checkroom_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'shopping_digital',
      label: '数码',
      icon: Icons.devices_outlined,
      kind: 'expense',
    ),
    // Expense — Transport
    BuiltInCategoryIcon(
      key: 'transport',
      label: '交通',
      icon: Icons.directions_bus_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'transport_metro',
      label: '地铁',
      icon: Icons.directions_transit_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'transport_taxi',
      label: '打车',
      icon: Icons.local_taxi_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'transport_car',
      label: '汽车',
      icon: Icons.directions_car_outlined,
      kind: 'expense',
    ),
    // Expense — Housing, Medical, Life
    BuiltInCategoryIcon(
      key: 'housing',
      label: '住房',
      icon: Icons.home_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'housing_utilities',
      label: '水电',
      icon: Icons.bolt_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'medical',
      label: '医疗',
      icon: Icons.medical_services_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'medical_pharmacy',
      label: '药品',
      icon: Icons.medication_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'entertainment',
      label: '娱乐',
      icon: Icons.sports_esports_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'entertainment_media',
      label: '影音',
      icon: Icons.movie_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'entertainment_sports',
      label: '运动',
      icon: Icons.fitness_center_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'communication',
      label: '通讯',
      icon: Icons.smartphone_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'study',
      label: '学习',
      icon: Icons.menu_book_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'pet',
      label: '宠物',
      icon: Icons.pets_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'travel',
      label: '旅行',
      icon: Icons.flight_outlined,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'social',
      label: '人情',
      icon: Icons.people_outline_rounded,
      kind: 'expense',
    ),
    BuiltInCategoryIcon(
      key: 'other_expense',
      label: '其它',
      icon: Icons.more_horiz_rounded,
      kind: 'expense',
    ),
    // Income
    BuiltInCategoryIcon(
      key: 'salary',
      label: '工资',
      icon: Icons.payments_outlined,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'salary_bonus',
      label: '奖金',
      icon: Icons.card_giftcard_outlined,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'investment',
      label: '理财',
      icon: Icons.trending_up_rounded,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'investment_interest',
      label: '利息',
      icon: Icons.savings_outlined,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'part_time',
      label: '兼职',
      icon: Icons.work_outline_rounded,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'red_packet',
      label: '红包',
      icon: Icons.redeem_outlined,
      kind: 'income',
    ),
    BuiltInCategoryIcon(
      key: 'other_income',
      label: '其它收入',
      icon: Icons.attach_money_rounded,
      kind: 'income',
    ),
  ];

  /// Returns built-in icon options ordered with [kind]-matching icons first.
  static List<BuiltInCategoryIcon> optionsForKind(String kind) {
    final primary = builtInOptions.where((o) => o.kind == kind);
    final secondary = builtInOptions.where((o) => o.kind != kind);
    return [...primary, ...secondary];
  }

  /// Whether [icon] is a valid custom uploaded image Data URI.
  static bool isCustomImageIcon(String? icon) {
    if (icon == null) return false;
    final trimmed = icon.trim();
    return trimmed.startsWith('data:image/') &&
        trimmed.length <= maxCustomIconDataUriLength &&
        _dataUriPattern.hasMatch(trimmed);
  }

  static const int maxCustomIconInputBytes = 10 * 1024 * 1024;
  static const int maxCustomIconSourceDimension = 4096;

  /// Decodes a custom image Data URI into bytes, using an in-memory LRU cache.
  /// Returns `null` if [icon] is not a valid custom image URI.
  static Uint8List? decodeCustomImageIcon(String? icon) {
    if (icon == null) return null;
    final key = icon.trim();
    final cached = _decodedCache.remove(key);
    if (cached != null) {
      _decodedCache[key] = cached;
      return cached;
    }
    if (!isCustomImageIcon(key)) return null;
    try {
      final comma = key.indexOf(',');
      final bytes = base64Decode(key.substring(comma + 1));
      if (bytes.isEmpty) return null;
      if (_decodedCache.length >= _maxCacheEntries) {
        _decodedCache.remove(_decodedCache.keys.first);
      }
      _decodedCache[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Center-crops any supported image bytes to a square [size]x[size] avatar
  /// and encodes a compact `data:image/(png|jpeg);base64,...` URI guaranteed to
  /// stay well within [maxCustomIconDataUriLength].
  static String encodeCustomIconBytes(
    Uint8List rawBytes, {
    int size = customIconTargetDimension,
  }) {
    if (rawBytes.isEmpty) {
      throw const FormatException('图片内容为空');
    }
    if (rawBytes.length > maxCustomIconInputBytes) {
      throw const FormatException('图片文件过大（上限 10 MB），请换一张较小的图片');
    }
    img.Image? decoded;
    try {
      decoded = img.decodeImage(rawBytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      throw const FormatException('无法解析所选图片，请更换 PNG/JPG/WebP 图片');
    }
    if (decoded.width <= 0 ||
        decoded.height <= 0 ||
        decoded.width > maxCustomIconSourceDimension ||
        decoded.height > maxCustomIconSourceDimension) {
      throw const FormatException('图片尺寸超出限制（最大 4096×4096）');
    }
    final oriented = img.bakeOrientation(decoded);
    final resized = img.copyResizeCropSquare(
      oriented,
      size: size,
      interpolation: img.Interpolation.average,
    );

    // Preserve alpha channel via PNG when the image has transparency and fits.
    if (resized.hasAlpha) {
      final pngBytes = img.encodePng(resized, level: 6);
      final pngUri = 'data:image/png;base64,${base64Encode(pngBytes)}';
      if (pngUri.length <= maxCustomIconDataUriLength) {
        return pngUri;
      }
    }

    // Otherwise encode compact JPEG, stepping down quality if needed.
    for (final quality in const [84, 72, 58, 45]) {
      final jpgBytes = img.encodeJpg(resized, quality: quality);
      final jpgUri = 'data:image/jpeg;base64,${base64Encode(jpgBytes)}';
      if (jpgUri.length <= maxCustomIconDataUriLength) {
        return jpgUri;
      }
    }

    // Final fallbacks at 96x96 then 64x64, enforcing maxCustomIconDataUriLength.
    for (final (dim, q) in const [(96, 65), (64, 55)]) {
      final smaller = img.copyResize(
        resized,
        width: dim,
        height: dim,
        interpolation: img.Interpolation.average,
      );
      final jpgBytes = img.encodeJpg(smaller, quality: q);
      final uri = 'data:image/jpeg;base64,${base64Encode(jpgBytes)}';
      if (uri.length <= maxCustomIconDataUriLength) {
        return uri;
      }
    }
    throw const FormatException('图片压缩后仍超出图标大小上限，请更换其他图片');
  }

  /// Returns a human-readable size label for a custom icon Data URI (e.g. `4.8 KB`).
  static String? customIconSizeLabel(String? icon) {
    final bytes = decodeCustomImageIcon(icon);
    if (bytes == null) return null;
    final kb = bytes.length / 1024.0;
    return '${kb.toStringAsFixed(1)} KB';
  }

  static IconData iconFor(String? iconKey, {String? name}) {
    final key = (iconKey ?? '').trim().toLowerCase();
    final n = name ?? '';

    for (final option in builtInOptions) {
      if (key == option.key) return option.icon;
    }

    if (key.contains('breakfast') || n.contains('早餐')) {
      return Icons.bakery_dining_outlined;
    }
    if (key.contains('lunch') || n.contains('午餐')) {
      return Icons.lunch_dining_outlined;
    }
    if (key.contains('supper') || n.contains('夜宵')) {
      return Icons.kebab_dining_outlined;
    }
    if (key.contains('dinner') || n.contains('晚餐')) {
      return Icons.ramen_dining_outlined;
    }
    if (key.contains('delivery') || n.contains('外卖')) {
      return Icons.delivery_dining_outlined;
    }
    if (key.contains('snack') || n.contains('零食')) {
      return Icons.cookie_outlined;
    }
    if (key.contains('coffee') || n.contains('咖啡') || n.contains('饮品') || n.contains('奶茶')) {
      return Icons.local_cafe_outlined;
    }
    if (key.contains('grocery') || n.contains('买菜') || n.contains('生鲜')) {
      return Icons.shopping_basket_outlined;
    }
    if (key.contains('food') || key.contains('utensil') || key.contains('dine') || n.contains('餐') || n.contains('吃')) {
      return Icons.restaurant_outlined;
    }
    if (key.contains('clothing') || n.contains('服饰') || n.contains('衣服')) {
      return Icons.checkroom_outlined;
    }
    if (key.contains('digital') || n.contains('数码') || n.contains('电子')) {
      return Icons.devices_outlined;
    }
    if (key.contains('daily') || n.contains('日用') || n.contains('日常')) {
      return Icons.cleaning_services_outlined;
    }
    if (key.contains('shop') || key.contains('bag') || n.contains('购')) {
      return Icons.shopping_bag_outlined;
    }
    if (key.contains('taxi') || n.contains('打车')) {
      return Icons.local_taxi_outlined;
    }
    if (key.contains('metro') || key.contains('train') || n.contains('地铁')) {
      return Icons.directions_transit_outlined;
    }
    if (key.contains('car') || n.contains('加油') || n.contains('停车') || n.contains('汽车')) {
      return Icons.directions_car_outlined;
    }
    if (key.contains('transport') || n.contains('交通') || n.contains('出行')) {
      return Icons.directions_bus_outlined;
    }
    if (key.contains('utilities') || n.contains('水电') || n.contains('燃气')) {
      return Icons.bolt_outlined;
    }
    if (key.contains('home') || key.contains('house') || key.contains('housing') || n.contains('住') || n.contains('房')) {
      return Icons.home_outlined;
    }
    if (key.contains('pharmacy') || n.contains('药')) {
      return Icons.medication_outlined;
    }
    if (key.contains('med') || key.contains('health') || n.contains('医')) {
      return Icons.medical_services_outlined;
    }
    if (key.contains('media') || n.contains('电影') || n.contains('影音')) {
      return Icons.movie_outlined;
    }
    if (key.contains('sport') || n.contains('运动') || n.contains('健身')) {
      return Icons.fitness_center_outlined;
    }
    if (key.contains('game') || key.contains('entertain') || n.contains('娱')) {
      return Icons.sports_esports_outlined;
    }
    if (key.contains('comm') || key.contains('phone') || n.contains('通讯') || n.contains('话费') || n.contains('宽带')) {
      return Icons.smartphone_outlined;
    }
    if (key.contains('pet') || n.contains('宠物') || n.contains('猫') || n.contains('狗')) {
      return Icons.pets_outlined;
    }
    if (key.contains('travel') || n.contains('旅行') || n.contains('机票')) {
      return Icons.flight_outlined;
    }
    if (key.contains('study') || key.contains('book') || n.contains('学') || n.contains('书')) {
      return Icons.menu_book_outlined;
    }
    if (key.contains('social') || key.contains('gift') || n.contains('人情') || n.contains('礼')) {
      return Icons.people_outline_rounded;
    }
    if (key.contains('bonus') || n.contains('奖金')) {
      return Icons.card_giftcard_outlined;
    }
    if (key.contains('part_time') || n.contains('兼职')) {
      return Icons.work_outline_rounded;
    }
    if (key.contains('red_packet') || n.contains('红包')) {
      return Icons.redeem_outlined;
    }
    if (key.contains('salary') || key.contains('wallet') || n.contains('工资') || n.contains('薪')) {
      return Icons.payments_outlined;
    }
    if (key.contains('interest') || n.contains('利息')) {
      return Icons.savings_outlined;
    }
    if (key.contains('invest') || key.contains('finance') || n.contains('理财') || n.contains('基金')) {
      return Icons.trending_up_rounded;
    }
    if (key.contains('refund') || n.contains('退')) {
      return Icons.undo_rounded;
    }
    if (key.contains('transfer') || n.contains('转')) {
      return Icons.swap_horiz_rounded;
    }
    return Icons.more_horiz_rounded;
  }

  /// Palette colors for donut chart & category badges matching Figma `04 统计报表`.
  static const List<Color> chartPalette = [
    Color(0xFF007AFF), // Electric Blue
    Color(0xFFFB5A5A), // Coral Red
    Color(0xFFF59E0B), // Amber Orange
    Color(0xFF10B981), // Emerald Green
    Color(0xFF8B5CF6), // Violet
    Color(0xFF06B6D4), // Cyan
    Color(0xFFEC4899), // Pink
    Color(0xFF64748B), // Slate
  ];

  static Color chartColorAt(int index) =>
      chartPalette[index % chartPalette.length];

  static IconData savingPlanIcon(String iconKey) {
    return switch (iconKey) {
      'compass' || 'travel' => Icons.explore_outlined,
      'sprout' || 'emergency' => Icons.eco_outlined,
      'laptop' || 'digital' => Icons.laptop_mac_outlined,
      'home' => Icons.home_outlined,
      'car' => Icons.directions_car_outlined,
      'gift' => Icons.card_giftcard_outlined,
      _ => Icons.savings_outlined,
    };
  }
}
