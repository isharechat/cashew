import 'dart:isolate';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/domain/category_icon_catalog.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';

/// Injectable image-picking hook for custom category icons (defaults to native
/// `image_picker` gallery/camera; injectable in widget tests).
typedef CategoryIconImagePicker = Future<Uint8List?> Function(
  ImageSource source,
);

Future<Uint8List?> _defaultPickCategoryIconImage(ImageSource source) async {
  final picker = ImagePicker();
  final file = await picker.pickImage(
    source: source,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 92,
  );
  if (file == null) return null;
  return file.readAsBytes();
}

/// Redesigned 两级分类维护页 matching Figma `28 分类管理 · 支出展开` (`35:7534`),
/// `28A 添加分类 · 内置图标` (`35:7661`), `28B 添加分类 · 自定义上传` (`35:7855`),
/// `28C 分类操作菜单 · 底部抽屉` (`35:8018`), and `28D 分类管理 · 深色` (`35:8169`).
///
/// Features:
/// - Compact top `支出 / 收入` segmented switcher with back & help buttons
/// - Expandable level-1 category cards with bottom-right `•••` sub-category badge,
///   outlined Electric Blue vertical-dots action trigger, and inline 5-column
///   level-2 grid ending with `+ 添加子类`
/// - Sticky bottom `+ 添加分类` primary CTA (owner-only; members see read-only hint)
/// - Unified Add/Edit bottom sheet supporting both curated built-in icons and
///   custom uploaded circular icons (gallery / camera, auto center-cropped &
///   compressed to compact offline/syncable Data URI)
class CashewCategoryManageScreen extends StatefulWidget {
  const CashewCategoryManageScreen({
    super.key,
    required this.controller,
    required this.ledgerId,
    this.onPickIconImage,
  });

  final CashewAppController controller;
  final String ledgerId;
  final CategoryIconImagePicker? onPickIconImage;

  @override
  State<CashewCategoryManageScreen> createState() =>
      _CashewCategoryManageScreenState();
}

class _CashewCategoryManageScreenState
    extends State<CashewCategoryManageScreen> {
  String _kind = 'expense';
  final Set<String> _expandedRoots = <String>{};
  final Set<String> _initializedKinds = <String>{};
  List<LocalCategory>? _ledgerCategoriesOverride;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _syncLedgerCategories();
  }

  @override
  void didUpdateWidget(covariant CashewCategoryManageScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (oldWidget.ledgerId != widget.ledgerId ||
        oldWidget.controller != widget.controller) {
      _ledgerCategoriesOverride = null;
      _expandedRoots.clear();
      _initializedKinds.clear();
      _syncLedgerCategories();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (widget.ledgerId != widget.controller.selectedLedgerId) {
      _syncLedgerCategories();
    }
  }

  Future<void> _syncLedgerCategories() async {
    if (widget.ledgerId == widget.controller.selectedLedgerId) {
      if (_ledgerCategoriesOverride != null && mounted) {
        setState(() => _ledgerCategoriesOverride = null);
      }
      return;
    }
    final loaded = await widget.controller.loadCategoriesForLedger(
      widget.ledgerId,
    );
    if (!mounted) return;
    setState(() => _ledgerCategoriesOverride = loaded);
  }

  List<LocalCategory> get _allCategories =>
      _ledgerCategoriesOverride ?? widget.controller.categories;

  bool get _isOwner {
    for (final ledger in widget.controller.ledgers) {
      if (ledger.id == widget.ledgerId) return ledger.role == 'owner';
    }
    return false;
  }

  List<LocalCategory> _roots(String kind) {
    final roots =
        _allCategories
            .where(
              (c) =>
                  c.kind == kind &&
                  c.parentId == null &&
                  c.archivedAt == null &&
                  c.deletedAt == null,
            )
            .toList()
          ..sort((a, b) {
            final bySort = a.sort.compareTo(b.sort);
            return bySort != 0 ? bySort : a.name.compareTo(b.name);
          });
    return roots;
  }

  List<LocalCategory> _children(String rootId, [String? kind]) {
    final targetKind = kind ?? _kind;
    final children =
        _allCategories
            .where(
              (c) =>
                  c.parentId == rootId &&
                  c.archivedAt == null &&
                  c.deletedAt == null &&
                  c.kind == targetKind,
            )
            .toList()
          ..sort((a, b) {
            final bySort = a.sort.compareTo(b.sort);
            return bySort != 0 ? bySort : a.name.compareTo(b.name);
          });
    return children;
  }

  void _ensureDefaultExpansion(List<LocalCategory> roots) {
    if (_initializedKinds.contains(_kind) || roots.isEmpty) return;
    _initializedKinds.add(_kind);
    // Expand the first primary category that has subcategories (matching
    // Figma `28 分类管理 · 支出展开`), falling back to the first root.
    LocalCategory? preferred;
    for (final root in roots) {
      if (_children(root.id).isNotEmpty) {
        preferred = root;
        break;
      }
    }
    preferred ??= roots.first;
    _expandedRoots.add(preferred.id);
  }

  Future<void> _openEditor({
    required String? categoryId,
    String? parentId,
  }) async {
    final saved = await showCashewBottomSheet<bool>(
      context: context,
      builder: (_) => _CategoryEditorSheet(
        controller: widget.controller,
        ledgerId: widget.ledgerId,
        kind: _kind,
        allCategories: _allCategories,
        categoryId: categoryId,
        parentId: parentId,
        onPickIconImage:
            widget.onPickIconImage ?? _defaultPickCategoryIconImage,
      ),
    );
    if (saved == true) {
      if (parentId != null) {
        _expandedRoots.add(parentId);
      }
      await _syncLedgerCategories();
      if (mounted) setState(() {});
    }
  }

  Future<void> _openActionSheet(LocalCategory category) async {
    final isRoot = category.parentId == null;
    final childrenCount = isRoot ? _children(category.id).length : 0;
    LocalCategory? parent;
    if (!isRoot) {
      for (final c in _allCategories) {
        if (c.id == category.parentId) {
          parent = c;
          break;
        }
      }
    }
    final action = await showCashewBottomSheet<String>(
      context: context,
      builder: (_) => _CategoryActionSheet(
        category: category,
        parentName: parent?.name,
        childrenCount: childrenCount,
        isOwner: _isOwner,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await _openEditor(categoryId: category.id, parentId: category.parentId);
      case 'add_child':
        await _openEditor(categoryId: null, parentId: category.id);
      case 'archive':
        await _confirmArchive(category.id, category.name);
      case 'delete':
        await _confirmDelete(category.id, category.name);
    }
  }

  Future<void> _openHelpSheet() {
    return showCashewHelpSheet(
      context: context,
      title: '分类维护说明',
      items: const [
        CashewHelpItem(
          icon: Icons.account_tree_rounded,
          title: '一级与二级分类',
          description: '点击一级分类卡片可展开或收起二级分类；支持直接记在一级分类或细分到二级分类。',
        ),
        CashewHelpItem(
          icon: Icons.tune_rounded,
          title: '快捷维护操作',
          description: '点击一级分类右侧蓝色「⋮」可编辑、添加子类、归档或删除；点击展开区中的二级分类图标即可维护对应子类。',
        ),
        CashewHelpItem(
          icon: Icons.image_outlined,
          title: '内置图标与自定义上传',
          description: '编辑或新增分类时，可在「内置图标」与「自定义上传」间切换；上传的图片会自动居中裁剪为 128×128 圆形图标，支持离线保存与多端同步。',
        ),
        CashewHelpItem(
          icon: Icons.archive_outlined,
          title: '归档与删除规则',
          description: '未被流水或周期任务引用且无子类的分类可直接删除；已被引用的分类请使用归档以完整保留历史账目。',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final roots = _roots(_kind);
              _ensureDefaultExpansion(roots);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopHeaderBar(
                    kind: _kind,
                    onBack: () => Navigator.of(context).maybePop(),
                    onKindChanged: (next) {
                      if (next == _kind) return;
                      setState(() => _kind = next);
                    },
                    onHelp: _openHelpSheet,
                  ),
                  if (!_isOwner)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.borderHairline),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 15,
                              color: colors.ink3,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '仅账本创建者可维护分类，当前为只读模式',
                                style: CashewTypography.caption(
                                  color: colors.ink2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: CashewPullToRefresh(
                      controller: widget.controller,
                      child: roots.isEmpty
                          ? LayoutBuilder(
                              builder: (context, constraints) =>
                                  SingleChildScrollView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: constraints.maxHeight,
                                      ),
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.category_outlined,
                                              size: 40,
                                              color: colors.ink3,
                                            ),
                                            const SizedBox(height: 10),
                                            Text(
                                              _kind == 'expense'
                                                  ? '暂无支出分类'
                                                  : '暂无收入分类',
                                              style: CashewTypography.body(
                                                color: colors.ink2,
                                              ),
                                            ),
                                            if (_isOwner) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                '点击下方「+ 添加分类」开始创建',
                                                style: CashewTypography.caption(
                                                  color: colors.ink3,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                              itemCount: roots.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final root = roots[index];
                                final children = _children(root.id);
                                final canExpand =
                                    _isOwner || children.isNotEmpty;
                                final expanded =
                                    canExpand &&
                                    _expandedRoots.contains(root.id);
                                return _PrimaryCategoryCard(
                                  key: Key('category_row_${root.id}'),
                                  root: root,
                                  children: children,
                                  isDark: isDark,
                                  isOwner: _isOwner,
                                  canExpand: canExpand,
                                  expanded: expanded,
                                  onToggleExpand: !canExpand
                                      ? null
                                      : () => setState(() {
                                          if (!_expandedRoots.remove(root.id)) {
                                            _expandedRoots.add(root.id);
                                          }
                                        }),
                                  onRootMenu: _isOwner
                                      ? () => _openActionSheet(root)
                                      : null,
                                  onChildTap: (child) {
                                    if (_isOwner) {
                                      _openActionSheet(child);
                                    }
                                  },
                                  onAddChild: _isOwner
                                      ? () => _openEditor(
                                          categoryId: null,
                                          parentId: root.id,
                                        )
                                      : null,
                                );
                              },
                            ),
                    ),
                  ),
                  if (_isOwner)
                    Container(
                      decoration: BoxDecoration(
                        color: colors.drawerFill,
                        border: Border(
                          top: BorderSide(color: colors.borderHairline),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          child: CashewPrimaryButton(
                            key: const Key('category_add_root_button'),
                            label: '添加分类',
                            leading: const Icon(
                              Icons.add_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                            fullWidth: true,
                            borderRadius: 12,
                            minHeight: 48,
                            onPressed: () => _openEditor(categoryId: null),
                          ),
                        ),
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

  Future<void> _confirmArchive(String id, String name) async {
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '归档分类',
      message: '归档「$name」将同时归档其下所有二级分类，并自动暂停引用它的周期记账任务。已归档分类不再参与记账。',
      confirmLabel: '归档',
      tone: CashewConfirmTone.warning,
      icon: Icons.archive_outlined,
    );
    if (!confirmed) return;
    try {
      final outcome = await widget.controller.archiveCategoryOffline(
        ledgerId: widget.ledgerId,
        categoryId: id,
      );
      await _syncLedgerCategories();
      if (!mounted) return;
      final paused = outcome.pausedRecurringTaskIds.length;
      final cascaded = outcome.cascadedChildIds.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已归档「${outcome.category.name}」'
            '${cascaded > 0 ? '，联动归档 $cascaded 个二级分类' : ''}'
            '${paused > 0 ? '，暂停 $paused 个周期任务' : ''}',
          ),
        ),
      );
    } on CategoryStorageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(categoryStorageErrorMessage(e))));
    }
  }

  Future<void> _confirmDelete(String id, String name) async {
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '删除分类',
      message: '确定删除「$name」吗？仅未被流水或周期任务引用、且无二级分类的分类可删除。',
      confirmLabel: '删除',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed) return;
    try {
      await widget.controller.deleteCategoryOffline(
        ledgerId: widget.ledgerId,
        categoryId: id,
      );
      await _syncLedgerCategories();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已删除「$name」')));
    } on CategoryStorageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(categoryStorageErrorMessage(e))));
    }
  }
}

/// Top navigation bar matching Figma `28 分类管理`:
/// Back chevron `<`, centered compact `支出 | 收入` pill, right `(?)` help button.
class _TopHeaderBar extends StatelessWidget {
  const _TopHeaderBar({
    required this.kind,
    required this.onBack,
    required this.onKindChanged,
    required this.onHelp,
  });

  final String kind;
  final VoidCallback onBack;
  final ValueChanged<String> onKindChanged;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            CashewHeaderIconButton.back(
              key: const Key('categories_back_button'),
              onTap: onBack,
            ),
            const Spacer(),
            _CompactKindSegmented(kind: kind, onChanged: onKindChanged),
            const Spacer(),
            CashewHeaderIconButton(
              key: const Key('categories_help_button'),
              icon: Icons.help_outline_rounded,
              iconSize: 23,
              tooltip: '分类维护说明',
              onTap: onHelp,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactKindSegmented extends StatelessWidget {
  const _CompactKindSegmented({required this.kind, required this.onChanged});

  final String kind;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget tab(String value, String label) {
      final active = kind == value;
      return Expanded(
        child: GestureDetector(
          key: Key('category_kind_$value'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            height: 36,
            decoration: BoxDecoration(
              color: active ? colors.surfaceCard : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: isDark
                            ? const Color(0x33000000)
                            : const Color(0x140F1C38),
                        offset: const Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: CashewTypography.cjk(
                fontSize: 15,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? colors.ink : colors.ink2,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 176,
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.segmentedTrack,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [tab('expense', '支出'), tab('income', '收入')]),
    );
  }
}

/// Level-1 expandable category card matching Figma `28` & `28D`:
/// - Header: 38px circular icon (+ `•••` badge when children exist), name,
///   outlined Electric Blue `(⋮)` action button, and expand/collapse chevron.
/// - Expanded body: soft inner rounded container with 5-column level-2 grid +
///   `+ 添加子类` action tile.
class _PrimaryCategoryCard extends StatelessWidget {
  const _PrimaryCategoryCard({
    super.key,
    required this.root,
    required this.children,
    required this.isDark,
    required this.isOwner,
    required this.canExpand,
    required this.expanded,
    this.onToggleExpand,
    this.onRootMenu,
    required this.onChildTap,
    this.onAddChild,
  });

  final LocalCategory root;
  final List<LocalCategory> children;
  final bool isDark;
  final bool isOwner;
  final bool canExpand;
  final bool expanded;
  final VoidCallback? onToggleExpand;
  final VoidCallback? onRootMenu;
  final ValueChanged<LocalCategory> onChildTap;
  final VoidCallback? onAddChild;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final subPanelBg = isDark ? colors.keypadDock : colors.canvasRecordStart;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 3),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('category_toggle_${root.id}'),
            onTap: onToggleExpand,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: Row(
                children: [
                  CashewCategoryIcon(
                    icon: root.icon,
                    name: root.name,
                    diameter: 40,
                    size: 23,
                    background: colors.surfaceMuted,
                    color: colors.ink2,
                    showSubIndicator: children.isNotEmpty,
                    subIndicatorColor: colors.ink3,
                    subIndicatorBorderColor: colors.surfaceCard,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      root.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.cjk(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: colors.ink,
                      ),
                    ),
                  ),
                  if (onRootMenu != null)
                    InkWell(
                      key: Key('category_actions_${root.name}'),
                      onTap: onRootMenu,
                      customBorder: const CircleBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.brandText,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.more_vert_rounded,
                            size: 20,
                            color: colors.brandText,
                          ),
                        ),
                      ),
                    ),
                  if (canExpand) ...[
                    const SizedBox(width: 2),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.chevron_right_rounded,
                      size: 21,
                      color: colors.ink3,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
              decoration: BoxDecoration(
                color: subPanelBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final itemWidth = (constraints.maxWidth / 5).floorToDouble();
                  return Wrap(
                    runSpacing: 14,
                    children: [
                      for (final child in children)
                        SizedBox(
                          width: itemWidth,
                          child: _SubCategoryGridTile(
                            key: Key('category_row_${child.id}'),
                            category: child,
                            onTap: isOwner ? () => onChildTap(child) : null,
                          ),
                        ),
                      if (onAddChild != null)
                        SizedBox(
                          width: itemWidth,
                          child: _AddSubCategoryTile(
                            key: Key('category_add_child_${root.id}'),
                            onTap: onAddChild!,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SubCategoryGridTile extends StatelessWidget {
  const _SubCategoryGridTile({super.key, required this.category, this.onTap});

  final LocalCategory category;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isCustom = CategoryIconCatalog.isCustomImageIcon(category.icon);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CashewCategoryIcon(
              icon: category.icon,
              name: category.name,
              diameter: 36,
              size: 26,
              background: isCustom ? colors.surfaceCard : Colors.transparent,
              color: colors.ink2,
              border: isCustom
                  ? Border.all(color: colors.borderSubtle, width: 1)
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CashewTypography.cjk(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: colors.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddSubCategoryTile extends StatelessWidget {
  const _AddSubCategoryTile({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.ink3,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.add_rounded,
                    size: 21,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '添加子类',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CashewTypography.cjk(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: colors.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom action menu matching Figma `28C 分类操作菜单 · 底部抽屉` (`35:8018`).
class _CategoryActionSheet extends StatelessWidget {
  const _CategoryActionSheet({
    required this.category,
    required this.parentName,
    required this.childrenCount,
    required this.isOwner,
  });

  final LocalCategory category;
  final String? parentName;
  final int childrenCount;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isRoot = category.parentId == null;
    final kindLabel = category.kind == 'expense' ? '支出' : '收入';
    final subtitle = isRoot
        ? '一级$kindLabel分类 · 含 $childrenCount 个二级分类'
        : '二级$kindLabel分类${parentName != null ? ' · 归属「$parentName」' : ''}';

    return CashewBottomSheetShell(
      title: category.name,
      onClose: () => Navigator.of(context).pop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CashewCategoryIcon(
                icon: category.icon,
                name: category.name,
                diameter: 34,
                size: 20,
                background: colors.surfaceMuted,
                color: colors.ink2,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  subtitle,
                  style: CashewTypography.caption(color: colors.ink3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isOwner)
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.borderHairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ActionMenuRow(
                    key: const Key('category_action_edit'),
                    title: '编辑分类',
                    subtitle: '修改名称、内置/自定义图标或排序',
                    titleColor: colors.ink,
                    onTap: () => Navigator.of(context).pop('edit'),
                  ),
                  if (isRoot) ...[
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: colors.divider,
                    ),
                    _ActionMenuRow(
                      key: const Key('category_action_add_child'),
                      title: '添加二级分类',
                      subtitle: '在「${category.name}」下新增子类',
                      titleColor: colors.brandText,
                      onTap: () => Navigator.of(context).pop('add_child'),
                    ),
                  ],
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colors.divider,
                  ),
                  _ActionMenuRow(
                    key: const Key('category_action_archive'),
                    title: '归档分类',
                    subtitle: isRoot ? '保留历史流水，同步归档其下子类' : '保留历史流水，不再用于新记账',
                    titleColor: colors.pending,
                    onTap: () => Navigator.of(context).pop('archive'),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colors.divider,
                  ),
                  _ActionMenuRow(
                    key: const Key('category_action_delete'),
                    title: '删除分类',
                    subtitle: isRoot ? '仅无子类且未被流水引用时可删除' : '仅未被流水或周期任务引用时可删除',
                    titleColor: colors.expense,
                    onTap: () => Navigator.of(context).pop('delete'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionMenuRow extends StatelessWidget {
  const _ActionMenuRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.titleColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Color titleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: CashewTypography.cjk(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: CashewTypography.caption(color: colors.ink3),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.ink3),
          ],
        ),
      ),
    );
  }
}

/// Human-readable error copy for local category storage errors.
String categoryStorageErrorMessage(CategoryStorageException e) {
  switch (e.errorCode) {
    case 'CATEGORY_NAME_CONFLICT':
      return '同层级已存在同名分类';
    case 'CATEGORY_HAS_ACTIVE_CHILDREN':
      return '该分类下还有二级分类，请先处理二级分类';
    case 'ENTITY_REFERENCED_ARCHIVE_ONLY':
      return '分类已被流水或周期任务引用，仅可归档';
    case 'CATEGORY_ARCHIVED':
      return '分类已归档';
    case 'CATEGORY_DEPTH_EXCEEDED':
      return '最多支持两级分类';
    case 'CATEGORY_CYCLE_FORBIDDEN':
      return '不允许的分类层级关系';
    default:
      return '操作失败：${e.message}';
  }
}

/// Add / edit category sheet matching Figma `28A 添加分类 · 内置图标` (`35:7661`)
/// & `28B 添加分类 · 自定义上传` (`35:7855`).
///
/// Supports:
/// - Level-1 and Level-2 category creation & editing (including parent display /
///   leaf reparenting and numeric sort order)
/// - Curated built-in icons tab (`内置图标`)
/// - Custom uploaded image icons tab (`自定义上传`, gallery/camera -> auto
///   square crop & 128×128 compression -> compact Base64 Data URI)
class _CategoryEditorSheet extends StatefulWidget {
  const _CategoryEditorSheet({
    required this.controller,
    required this.ledgerId,
    required this.kind,
    required this.allCategories,
    required this.onPickIconImage,
    this.categoryId,
    this.parentId,
  });

  final CashewAppController controller;
  final String ledgerId;
  final String kind;
  final List<LocalCategory> allCategories;
  final CategoryIconImagePicker onPickIconImage;
  final String? categoryId;
  final String? parentId;

  @override
  State<_CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<_CategoryEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _sortController;
  late String _icon;
  late String _lastBuiltInIcon;
  late String _iconMode; // 'builtin' | 'custom'
  String? _selectedParentId;
  bool _hasActiveChildren = false;
  bool _processingImage = false;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.categoryId != null;

  List<LocalCategory> get _availableRoots {
    return widget.allCategories
        .where(
          (c) =>
              c.kind == widget.kind &&
              c.parentId == null &&
              c.archivedAt == null &&
              c.deletedAt == null &&
              c.id != widget.categoryId,
        )
        .toList()
      ..sort((a, b) {
        final bySort = a.sort.compareTo(b.sort);
        return bySort != 0 ? bySort : a.name.compareTo(b.name);
      });
  }

  String? get _parentName {
    if (_selectedParentId == null) return null;
    for (final c in widget.allCategories) {
      if (c.id == _selectedParentId) return c.name;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    LocalCategory? existing;
    for (final category in widget.allCategories) {
      if (category.id == widget.categoryId) {
        existing = category;
        break;
      }
    }
    if (existing != null) {
      _hasActiveChildren = widget.allCategories.any(
        (c) =>
            c.parentId == existing!.id &&
            c.deletedAt == null &&
            c.archivedAt == null,
      );
    }
    _selectedParentId = existing?.parentId ?? widget.parentId;
    final defaultBuiltIn = widget.kind == 'income'
        ? 'salary'
        : (widget.parentId != null ? 'food_breakfast' : 'food_dining');
    final initialIcon = existing?.icon ?? defaultBuiltIn;
    _icon = initialIcon;
    _lastBuiltInIcon = CategoryIconCatalog.isCustomImageIcon(initialIcon)
        ? defaultBuiltIn
        : initialIcon;
    _iconMode = CategoryIconCatalog.isCustomImageIcon(initialIcon)
        ? 'custom'
        : 'builtin';

    // Default sort for new category places it at the end of its sibling group.
    int defaultSort = existing?.sort ?? 0;
    if (existing == null) {
      final siblings = widget.allCategories.where(
        (c) =>
            c.kind == widget.kind &&
            c.parentId == _selectedParentId &&
            c.archivedAt == null &&
            c.deletedAt == null,
      );
      var maxSort = -1;
      for (final s in siblings) {
        if (s.sort > maxSort) maxSort = s.sort;
      }
      defaultSort = maxSort + 1;
    }

    _nameController = TextEditingController(text: existing?.name ?? '');
    _sortController = TextEditingController(text: '$defaultSort');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sortController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomImage(ImageSource source) async {
    setState(() {
      _processingImage = true;
      _error = null;
    });
    try {
      final rawBytes = await widget.onPickIconImage(source);
      if (!mounted) return;
      if (rawBytes == null || rawBytes.isEmpty) {
        setState(() => _processingImage = false);
        return;
      }
      final dataUri = rawBytes.length > 65536
          ? await Isolate.run(
              () => CategoryIconCatalog.encodeCustomIconBytes(rawBytes),
            )
          : CategoryIconCatalog.encodeCustomIconBytes(rawBytes);
      if (!mounted) return;
      setState(() {
        _icon = dataUri;
        _iconMode = 'custom';
        _processingImage = false;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _processingImage = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _processingImage = false;
        _error = source == ImageSource.camera
            ? '无法打开相机，请改用「从相册选择」'
            : '读取图片失败，请重试';
      });
    }
  }

  Future<void> _pickParentRoot() async {
    final roots = _availableRoots;
    if (roots.isEmpty) return;
    final colors = context.cashewColors;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: colors.scrim,
      builder: (sheetCtx) => CashewBottomSheetShell(
        title: '选择上级分类',
        onClose: () => Navigator.of(sheetCtx).pop(),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                '设为一级分类（无上级）',
                style: CashewTypography.body(color: colors.ink),
              ),
              trailing: _selectedParentId == null
                  ? Icon(Icons.check_rounded, color: colors.brandText)
                  : null,
              onTap: () => Navigator.of(sheetCtx).pop('__ROOT__'),
            ),
            for (final root in roots)
              ListTile(
                leading: CashewCategoryIcon(
                  icon: root.icon,
                  name: root.name,
                  diameter: 34,
                  size: 20,
                  background: colors.surfaceMuted,
                  color: colors.ink2,
                ),
                title: Text(
                  root.name,
                  style: CashewTypography.body(color: colors.ink),
                ),
                trailing: _selectedParentId == root.id
                    ? Icon(Icons.check_rounded, color: colors.brandText)
                    : null,
                onTap: () => Navigator.of(sheetCtx).pop(root.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedParentId = picked == '__ROOT__' ? null : picked;
    });
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final sort = int.tryParse(_sortController.text.trim()) ?? 0;
    if (name.isEmpty) {
      setState(() => _error = '请输入分类名称');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        await widget.controller.updateCategoryOffline(
          ledgerId: widget.ledgerId,
          categoryId: widget.categoryId!,
          name: name,
          icon: _icon,
          sort: sort,
          clearParent: _selectedParentId == null,
          parentId: _selectedParentId,
        );
      } else {
        await widget.controller.createCategoryOffline(
          ledgerId: widget.ledgerId,
          kind: widget.kind,
          name: name,
          icon: _icon,
          parentId: _selectedParentId,
          sort: sort,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on CategoryStorageException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = categoryStorageErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = _isEdit
        ? '编辑分类'
        : (_selectedParentId != null ? '添加二级分类' : '添加分类');
    final isCustomSelected = CategoryIconCatalog.isCustomImageIcon(_icon);
    final options = CategoryIconCatalog.optionsForKind(widget.kind);
    final canChangeParent =
        _isEdit && !_hasActiveChildren && _availableRoots.isNotEmpty;

    return CashewBottomSheetShell(
      title: title,
      onClose: () => Navigator.of(context).pop(false),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preview + Name + Parent/Sort Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.borderHairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CashewCategoryIcon(
                        key: const Key('category_editor_icon_preview'),
                        icon: _icon,
                        name: _nameController.text.trim(),
                        diameter: 50,
                        size: 24,
                        background: isCustomSelected
                            ? colors.surfaceMuted
                            : colors.brandSoftBg,
                        color: colors.brandText,
                        border: Border.all(color: colors.brandText, width: 1.6),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const Key('category_editor_name_field'),
                          controller: _nameController,
                          maxLength: 20,
                          textInputAction: TextInputAction.done,
                          style: CashewTypography.cjk(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: colors.ink,
                          ),
                          decoration: InputDecoration(
                            hintText: '请输入分类名称',
                            hintStyle: CashewTypography.body(
                              color: colors.inputPlaceholderOnWhite,
                            ),
                            counterText: '',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? colors.inputFill
                                : colors.surfaceSubtle,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: colors.borderSubtle,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: colors.borderSubtle,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: colors.brandText,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (_parentName != null || canChangeParent)
                        InkWell(
                          key: const Key('category_editor_parent_chip'),
                          onTap: canChangeParent ? _pickParentRoot : null,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.brandSoftBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _parentName != null
                                      ? '上级分类：$_parentName'
                                      : '一级分类',
                                  style: CashewTypography.cjk(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: colors.brandText,
                                  ),
                                ),
                                if (canChangeParent) ...[
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.unfold_more_rounded,
                                    size: 14,
                                    color: colors.brandText,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceMuted,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            widget.kind == 'expense' ? '一级支出分类' : '一级收入分类',
                            style: CashewTypography.cjk(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: colors.ink2,
                            ),
                          ),
                        ),
                      const Spacer(),
                      Text(
                        '排序',
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 64,
                        child: TextField(
                          key: const Key('category_editor_sort_field'),
                          controller: _sortController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: CashewTypography.numeric(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: colors.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? colors.inputFill
                                : colors.surfaceSubtle,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(
                                color: colors.borderSubtle,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(
                                color: colors.borderSubtle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Icon Source Switcher (内置图标 | 自定义上传)
            Container(
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: colors.segmentedTrack,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  _IconModeTab(
                    key: const Key('category_icon_tab_builtin'),
                    label: '内置图标',
                    active: _iconMode == 'builtin',
                    onTap: () => setState(() => _iconMode = 'builtin'),
                  ),
                  _IconModeTab(
                    key: const Key('category_icon_tab_custom'),
                    label: '自定义上传',
                    active: _iconMode == 'custom',
                    onTap: () => setState(() => _iconMode = 'custom'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (_iconMode == 'builtin')
              _BuiltInIconGridCard(
                options: options,
                selectedKey: isCustomSelected ? null : _icon,
                onSelected: (key) {
                  setState(() {
                    _icon = key;
                    _lastBuiltInIcon = key;
                    _error = null;
                  });
                },
              )
            else
              _CustomIconUploadCard(
                icon: _icon,
                hasCustomIcon: isCustomSelected,
                processing: _processingImage,
                onPickGallery: () => _pickCustomImage(ImageSource.gallery),
                onPickCamera: () => _pickCustomImage(ImageSource.camera),
                onResetToBuiltIn: () {
                  setState(() {
                    _icon = _lastBuiltInIcon;
                    _iconMode = 'builtin';
                    _error = null;
                  });
                },
              ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const Key('category_editor_error'),
                style: CashewTypography.caption(color: colors.expense),
              ),
            ],
            const SizedBox(height: 14),
            CashewPrimaryButton(
              key: const Key('category_editor_save'),
              label: '保存',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 48,
              isLoading: _submitting,
              onPressed: (_submitting || _processingImage) ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _IconModeTab extends StatelessWidget {
  const _IconModeTab({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: active ? colors.surfaceCard : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: colors.shadowAmbient,
                      offset: const Offset(0, 1),
                      blurRadius: 4,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: CashewTypography.cjk(
              fontSize: 13.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? colors.brandText : colors.ink2,
            ),
          ),
        ),
      ),
    );
  }
}

class _BuiltInIconGridCard extends StatelessWidget {
  const _BuiltInIconGridCard({
    required this.options,
    required this.selectedKey,
    required this.onSelected,
  });

  final List<BuiltInCategoryIcon> options;
  final String? selectedKey;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      height: 252,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline),
      ),
      child: GridView.builder(
        itemCount: options.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 8,
          crossAxisSpacing: 4,
          mainAxisExtent:
              40 + 5 + MediaQuery.textScalerOf(context).scale(11.5) * 1.6,
        ),
        itemBuilder: (context, index) {
          final item = options[index];
          final active = selectedKey == item.key;
          return InkWell(
            key: Key('category_icon_option_${item.key}'),
            onTap: () => onSelected(item.key),
            borderRadius: BorderRadius.circular(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: active ? colors.brandSoftBg : colors.surfaceMuted,
                    shape: BoxShape.circle,
                    border: active
                        ? Border.all(color: colors.brandText, width: 1.8)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    item.icon,
                    size: 24,
                    color: active ? colors.brandText : colors.ink2,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CashewTypography.cjk(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? colors.brandText : colors.ink2,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomIconUploadCard extends StatelessWidget {
  const _CustomIconUploadCard({
    required this.icon,
    required this.hasCustomIcon,
    required this.processing,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onResetToBuiltIn,
  });

  final String icon;
  final bool hasCustomIcon;
  final bool processing;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onResetToBuiltIn;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final sizeLabel = hasCustomIcon
        ? CategoryIconCatalog.customIconSizeLabel(icon)
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: processing
                ? SizedBox(
                    height: 92,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: colors.brandText,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '正在裁剪并压缩图标...',
                            style: CashewTypography.caption(color: colors.ink2),
                          ),
                        ],
                      ),
                    ),
                  )
                : hasCustomIcon
                ? Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Column(
                            children: [
                              CashewCategoryIcon(
                                key: const Key('category_custom_preview_large'),
                                icon: icon,
                                diameter: 68,
                                size: 30,
                                border: Border.all(
                                  color: colors.surfaceCard,
                                  width: 2.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '大图标预览',
                                style: CashewTypography.caption(
                                  color: colors.ink3,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 34),
                          Column(
                            children: [
                              CashewCategoryIcon(
                                icon: icon,
                                diameter: 38,
                                size: 18,
                                border: Border.all(
                                  color: colors.surfaceCard,
                                  width: 2,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '列表尺寸',
                                style: CashewTypography.caption(
                                  color: colors.ink3,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (sizeLabel != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          '已就绪 · 128×128 · $sizeLabel',
                          key: const Key('category_custom_size_label'),
                          style: CashewTypography.caption(color: colors.income),
                        ),
                      ],
                    ],
                  )
                : Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: colors.brandSoftBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 28,
                          color: colors.brandText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '上传自定义分类图标',
                        style: CashewTypography.labelMedium(color: colors.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '支持 PNG / JPG / WebP，自动居中裁剪为圆形',
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('category_icon_pick_gallery'),
                  onTap: processing ? null : onPickGallery,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.brandSoftBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.brandText.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                          color: colors.brandText,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '从相册选择',
                          style: CashewTypography.cjk(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: colors.brandText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  key: const Key('category_icon_pick_camera'),
                  onTap: processing ? null : onPickCamera,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.borderSubtle),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.photo_camera_outlined,
                          size: 18,
                          color: colors.ink,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '拍照上传',
                          style: CashewTypography.cjk(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: colors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '自动居中裁剪为圆形并压缩至 128×128，支持离线保存与多端同步',
            textAlign: TextAlign.center,
            style: CashewTypography.caption(color: colors.ink3),
          ),
          if (hasCustomIcon) ...[
            const SizedBox(height: 6),
            TextButton(
              key: const Key('category_icon_clear_custom'),
              onPressed: processing ? null : onResetToBuiltIn,
              child: Text(
                '恢复使用内置图标',
                style: CashewTypography.cjk(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.expense,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
