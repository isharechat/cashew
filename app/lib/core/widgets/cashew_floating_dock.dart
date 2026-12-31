import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum CashewDockTab {
  bill('账单'),
  asset('资产');

  const CashewDockTab(this.label);
  final String label;
}

/// Authoritative frosted-glass `FloatingDock` (`3:259` & `3:73`).
///
/// Exact geometry: `258 × 64`, `r = 32`, `BackdropFilter`, left `账单` tab,
/// centered `50 × 50` electric-blue `+` FAB with blue glow, right `资产` tab.
class CashewFloatingDock extends StatelessWidget {
  const CashewFloatingDock({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    required this.onTapAdd,
  });

  final CashewDockTab activeTab;
  final ValueChanged<CashewDockTab> onSelectTab;
  final VoidCallback onTapAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    const dockRadius = BorderRadius.all(Radius.circular(CashewRadius.dock));

    return Center(
      child: Container(
        width: 258,
        height: 64,
        decoration: BoxDecoration(
          borderRadius: dockRadius,
          boxShadow: [
            BoxShadow(
              color: colors.shadowDock,
              offset: const Offset(0, 8),
              blurRadius: 24,
              spreadRadius: 0,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: dockRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              decoration: BoxDecoration(
                color: colors.dockFill,
                borderRadius: dockRadius,
                border: Border.all(color: colors.dockBorder, width: 1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _DockTabItem(
                    key: const Key('dock_tab_bill'),
                    label: CashewDockTab.bill.label,
                    icon: Icons.receipt_long_outlined,
                    active: activeTab == CashewDockTab.bill,
                    onTap: () => onSelectTab(CashewDockTab.bill),
                  ),
                  _DockAddFab(key: const Key('dock_fab_add'), onTap: onTapAdd),
                  _DockTabItem(
                    key: const Key('dock_tab_asset'),
                    label: CashewDockTab.asset.label,
                    icon: Icons.account_balance_wallet_outlined,
                    active: activeTab == CashewDockTab.asset,
                    onTap: () => onSelectTab(CashewDockTab.asset),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTabItem extends StatelessWidget {
  const _DockTabItem({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final iconColor = active ? colors.brandIcon : colors.ink3;
    final textColor = active ? colors.brandText : colors.ink2;

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: SizedBox(
          width: 64,
          height: 50,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: iconColor),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.dockTab(
                  color: textColor,
                  active: active,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockAddFab extends StatelessWidget {
  const _DockAddFab({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    const fabRadius = BorderRadius.all(Radius.circular(CashewRadius.fab));

    return Semantics(
      button: true,
      label: '记一笔',
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          gradient: colors.primaryGradient,
          borderRadius: fabRadius,
          boxShadow: [
            BoxShadow(
              color: colors.shadowFabBlue,
              offset: const Offset(0, 6),
              blurRadius: 14,
              spreadRadius: 0,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: fabRadius,
          child: InkWell(
            onTap: onTap,
            borderRadius: fabRadius,
            child: const Center(
              child: Icon(Icons.add_rounded, size: 30, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
