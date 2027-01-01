import 'package:material_ui/material_ui.dart';

import '../domain/account_catalog.dart';
import '../theme/theme.dart';

/// Bank logos and payment badges from Figma 20:3992, 20:3828 and 3:467.
class CashewAccountIcon extends StatelessWidget {
  const CashewAccountIcon({
    super.key,
    required this.iconKey,
    required this.subType,
    this.size = 34,
  });

  final String iconKey;
  final String subType;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bank = AccountCatalog.findBankIcon(iconKey);
    final platform = bank == null
        ? AccountCatalog.findPlatformIcon(iconKey)
        : null;
    final type = AccountCatalog.findSubType(subType);
    if (bank != null || platform != null) {
      return Image.asset(
        'assets/accounts/${bank?.iconKey ?? platform!.iconKey}.png',
        width: size,
        height: size,
        excludeFromSemantics: true,
      );
    }
    if (type != null) {
      return Image.asset(
        'assets/accounts/${type.key}.png',
        width: size,
        height: size,
        excludeFromSemantics: true,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color(AccountCatalog.iconBrandColorHex(iconKey, subType)),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '…',
          style: CashewTypography.cjk(
            fontSize: size * 0.4,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
