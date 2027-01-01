part of 'saving_plans_screen.dart';

/// Figma 07A–07E. The route returns true when a plan was archived.
class _SavingPlanForm extends StatefulWidget {
  const _SavingPlanForm({required this.controller, this.existing});

  final CashewAppController controller;
  final LocalSavingPlan? existing;

  @override
  State<_SavingPlanForm> createState() => _SavingPlanFormState();
}

class _SavingPlanFormState extends State<_SavingPlanForm> {
  late final TextEditingController _name;
  late String _start;
  int? _targetCent;
  String? _end;
  late String _icon;
  String? _accountId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final plan = widget.existing;
    _name = TextEditingController(text: plan?.name);
    _targetCent = plan?.targetAmountCent;
    _start = plan?.startDate ?? widget.controller.todayBizDate;
    _end = plan?.endDate;
    _icon = plan?.icon ?? 'compass';
    _accountId = plan?.accountId;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickAmount() async {
    FocusScope.of(context).unfocus();
    final picked = await CashewAmountKeypadSheet.show(
      context,
      sheetKey: const Key('plan_amount_keypad_sheet'),
      closeKey: const Key('plan_amount_keypad_close_btn'),
      displayKey: const Key('plan_amount_keypad_display'),
      errorKey: const Key('plan_amount_keypad_error'),
      confirmKey: const Key('plan_amount_keypad_confirm_btn'),
      clearKey: const Key('plan_amount_keypad_clear_btn'),
      initialCent: _targetCent,
    );
    if (mounted && picked != null) {
      setState(() {
        _targetCent = picked.cents;
        _error = null;
      });
    }
  }

  Future<void> _pickAccount() async {
    FocusScope.of(context).unfocus();
    final picked = await RecordAccountPickerSheet.show(
      context,
      controller: widget.controller,
      title: '选择账户',
      accounts: widget.controller.accounts
          .where(
            (a) =>
                a.archivedAt == null &&
                a.deletedAt == null &&
                // 投资理财账户不可绑定存钱计划（docs/design.md §5.3）。
                a.accountGroup != 'investment',
          )
          .toList(),
      initialAccountId: _accountId,
      compact: true,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _accountId = picked;
      _error = null;
    });
  }

  Future<void> _submit(
    Future<void> Function() operation, {
    bool archived = false,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await operation();
      if (mounted) Navigator.of(context).pop(archived);
    } on AccountStorageException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _save() {
    FocusScope.of(context).unfocus();
    final accountId = _accountId;
    if (accountId == null || accountId.isEmpty) {
      setState(() => _error = '请选择绑定账户');
      return;
    }
    final target = _targetCent;
    if (target == null ||
        target <= 0 ||
        target > CashewMoneyFormat.maxSingleAmountCent) {
      setState(() => _error = '目标金额须在 ¥0.01 至 ¥999,999,999.99 之间，最多两位小数');
      return;
    }
    final plan = widget.existing;
    _submit(() async {
      if (plan == null) {
        await widget.controller.createSavingPlan(
          name: _name.text,
          icon: _icon,
          targetAmountCent: target,
          accountId: accountId,
          startDate: _start,
          endDate: _end,
        );
      } else {
        await widget.controller.updateSavingPlan(
          planId: plan.id,
          name: _name.text,
          icon: _icon,
          targetAmountCent: target,
          accountId: accountId,
          startDate: _start,
          endDate: _end,
        );
      }
    });
  }

  Future<void> _manage({required bool delete}) async {
    FocusScope.of(context).unfocus();
    final plan = widget.existing!;
    final archive = plan.status == 'active';
    final title = delete
        ? '删除计划'
        : archive
        ? '归档计划'
        : '恢复计划';
    final message = delete
        ? '确认从存钱计划列表删除该计划？'
        : archive
        ? '归档后仍可查看历史存入记录。'
        : '确认将该计划恢复到进行中？';
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: title,
      message: message,
      confirmLabel: '确定',
      tone: delete
          ? CashewConfirmTone.destructive
          : archive
          ? CashewConfirmTone.warning
          : CashewConfirmTone.primary,
      icon: delete
          ? Icons.delete_outline_rounded
          : archive
          ? Icons.archive_outlined
          : Icons.restore_rounded,
    );
    if (!mounted || !confirmed) return;
    await _submit(
      () => delete
          ? widget.controller.deleteSavingPlan(plan.id)
          : widget.controller.setSavingPlanArchived(plan.id, archive),
      archived: !delete && archive,
    );
  }

  Widget _icons(BuildContext context) {
    final colors = context.cashewColors;
    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '计划图标',
              style: CashewTypography.primaryButton(color: colors.ink),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                for (final (key, label) in const [
                  ('compass', '旅行'),
                  ('sprout', '储蓄'),
                  ('laptop', '数码'),
                  ('home', '住房'),
                  ('car', '汽车'),
                  ('gift', '礼物'),
                ])
                  Semantics(
                    selected:
                        CategoryIconCatalog.savingPlanIcon(_icon) ==
                        CategoryIconCatalog.savingPlanIcon(key),
                    child: CashewHeaderIconButton(
                      icon: CategoryIconCatalog.savingPlanIcon(key),
                      tooltip: label,
                      size: 44,
                      iconSize: 19,
                      elevated: false,
                      backgroundColor: colors.keypadDock,
                      iconColor:
                          CategoryIconCatalog.savingPlanIcon(_icon) ==
                              CategoryIconCatalog.savingPlanIcon(key)
                          ? colors.brandText
                          : colors.ink2,
                      onTap: () => setState(() => _icon = key),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final plan = widget.existing;
    final account = widget.controller.accounts
        .where((a) => a.id == _accountId)
        .firstOrNull;
    Widget managementButton(String label, {bool delete = false}) => Expanded(
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: colors.surfaceCard,
          foregroundColor: delete ? colors.expense : colors.ink,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: () => _manage(delete: delete),
        child: Text(label),
      ),
    );
    return CashewTaskPage(
      backKey: const Key('plan_form_back_btn'),
      title: plan == null ? '新建存钱计划' : '编辑存钱计划',
      child: AbsorbPointer(
        absorbing: _saving,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _icons(context),
              const SizedBox(height: 12),
              CashewFormCard(
                children: [
                  CashewFormRow(
                    label: '计划名称',
                    child: CashewTaskNameField(
                      controller: _name,
                      fieldKey: const Key('plan_form_name_input'),
                      hint: '例如：旅行基金',
                    ),
                  ),
                  CashewFormRow(
                    key: const Key('plan_form_target_input'),
                    label: '目标金额（元）',
                    onTap: _pickAmount,
                    child: Text(
                      _targetCent == null
                          ? '请输入金额'
                          : CashewMoneyFormat.formatCents(_targetCent!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CashewFormCard(
                children: [
                  CashewFormRow(
                    key: const Key('plan_form_account'),
                    label: '绑定账户',
                    onTap: _pickAccount,
                    child: Text(
                      account?.name ?? '请选择账户',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  CashewDateRangeFields(
                    keyPrefix: 'plan_form',
                    start: _start,
                    end: _end,
                    onChanged: (start, end) => setState(() {
                      _start = start;
                      _end = end;
                      _error = null;
                    }),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: CashewTypography.labelMedium(color: colors.expense),
                ),
              ],
              const SizedBox(height: 12),
              CashewPrimaryButton(
                key: const Key('plan_form_save_btn'),
                label: '保存',
                fullWidth: true,
                minHeight: 48,
                borderRadius: 14,
                isLoading: _saving,
                onPressed: _save,
              ),
              if (plan != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    managementButton(plan.status == 'active' ? '归档计划' : '恢复计划'),
                    const SizedBox(width: 12),
                    managementButton('删除计划', delete: true),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
