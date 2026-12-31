import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../accounts/asset_overview_tab.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/ledgers_screen.dart';
import '../profile/profile_screen.dart';
import '../search/bill_search_screen.dart';
import '../stats/statistics_screen.dart';
import '../transactions/bill_home_tab.dart';
import '../transactions/record_transaction_screen.dart';
import 'pull_to_refresh_sync.dart';

/// Authenticated root shell matching Figma `cashew原型图` 1:1:
/// - `FloatingDock` (`账单` | `+` 记一笔 | `资产`)
/// - Bill tab: `01 / 01B / 01C 账单首页` + `11 / 12 / 13 日期选择` + `09 账单详情`
/// - Asset tab: `03 资产总览` + `20 / 21 / 22 添加资产` + 资产/信用卡详情与对账
/// - `+` FAB: `02 / 05 记一笔`
/// - Top navigation entries: `10` 搜索, `04` 统计, `08` 我的, `23` 多账本
class CashewMainShell extends StatefulWidget {
  const CashewMainShell({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<CashewMainShell> createState() => _CashewMainShellState();
}

class _CashewMainShellState extends State<CashewMainShell> {
  CashewDockTab _activeTab = CashewDockTab.bill;

  void _openRecordScreen() {
    Navigator.of(context).push(
      _slideUpRoute<void>(
        builder: (_) => RecordTransactionScreen(controller: widget.controller),
      ),
    );
  }

  /// `记一笔` page pops up from the bottom (user-approved interaction):
  /// slide-up entrance with a curved ease, reversed on dismiss.
  static Route<T> _slideUpRoute<T>({required WidgetBuilder builder}) {
    return PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  void _openSearchScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BillSearchScreen(controller: widget.controller),
      ),
    );
  }

  void _openStatsScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatisticsScreen(controller: widget.controller),
      ),
    );
  }

  void _openProfileScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(controller: widget.controller),
      ),
    );
  }

  void _openLedgersScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CashewLedgersScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final isBillTab = _activeTab == CashewDockTab.bill;
              return Stack(
                children: [
                  Column(
                    children: [
                      // Top header / tab bar stays pinned; only the region
                      // below it participates in pull-to-refresh scrolling.
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          CashewSpacing.s4,
                          CashewSpacing.s3,
                          CashewSpacing.s4,
                          0,
                        ),
                        child: isBillTab
                            ? BillHomeTopBar(
                                controller: ctrl,
                                onOpenSearch: _openSearchScreen,
                                onOpenStats: _openStatsScreen,
                                onOpenProfile: _openProfileScreen,
                              )
                            : AssetOverviewTopBar(controller: ctrl),
                      ),
                      Expanded(
                        child: CashewPullToRefresh(
                          key: const Key('main_pull_to_refresh'),
                          controller: ctrl,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  CashewSpacing.s4,
                                  16,
                                  CashewSpacing.s4,
                                  CashewSpacing.dockClearance,
                                ),
                                sliver: isBillTab
                                    ? BillHomeTabView(
                                        controller: ctrl,
                                        onOpenSearch: _openSearchScreen,
                                        onOpenStats: _openStatsScreen,
                                        onOpenProfile: _openProfileScreen,
                                        onOpenLedgers: _openLedgersScreen,
                                        showTopHeader: false,
                                      )
                                    : SliverToBoxAdapter(
                                        child: AssetOverviewTabView(
                                          controller: ctrl,
                                          showTopHeader: false,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: MediaQuery.paddingOf(context).bottom
                        .clamp(26.0, double.infinity),
                    child: CashewFloatingDock(
                      activeTab: _activeTab,
                      onSelectTab: (tab) => setState(() => _activeTab = tab),
                      onTapAdd: _openRecordScreen,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
