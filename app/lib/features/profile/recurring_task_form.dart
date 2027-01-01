part of 'recurring_tasks_screen.dart';

class _RecurringTaskForm extends StatefulWidget {
  const _RecurringTaskForm({required this.controller, this.existing});
  final CashewAppController controller;
  final RecurringTaskDto? existing;
  @override
  State<_RecurringTaskForm> createState() => _RecurringTaskFormState();
}

class _RecurringTaskFormState extends State<_RecurringTaskForm> {
  late final TextEditingController _name;
  late String _type, _frequency, _start, _executionTime;
  String? _accountId, _toId, _ledgerId, _categoryId, _end, _error;
  int? _amountCent;
  late int _day, _month;
  bool _busy = false;
  bool get _transfer => _type == 'transfer';
  CashewAppController get _ctrl => widget.controller;
  List<LocalAccount> get _accounts {
    final lid = _ledgerId;
    if (lid == null) {
      return _ctrl.accounts
          .where(
            (a) =>
                a.archivedAt == null &&
                a.deletedAt == null &&
                // 投资理财账户不可用于周期任务（docs/design.md §5.3）。
                a.accountGroup != 'investment',
          )
          .toList();
    }
    return _ctrl
        .selectableAccountsForLedger(lid, allowMemberInflow: false)
        .ownAccounts;
  }

  ({
    List<LocalAccount> ownAccounts,
    List<LocalLedgerBoundAccount> memberAccounts,
  })
  _selectableAccounts({required bool to}) {
    final lid = _ledgerId;
    if (lid == null) {
      return (ownAccounts: _accounts, memberAccounts: const []);
    }
    final allowMember = (_type == 'income' && !to) || (_transfer && to);
    return _ctrl.selectableAccountsForLedger(
      lid,
      allowMemberInflow: allowMember,
    );
  }

  Map<String, String> get _categories {
    final categories = _ctrl.allCategories.where(
      (c) =>
          c.kind == _type &&
          c.ledgerId == _ledgerId &&
          c.archivedAt == null &&
          c.deletedAt == null,
    );
    return {
      for (final root in categories.where((c) => c.parentId == null)) ...{
        root.id: root.name,
        for (final child in categories.where((c) => c.parentId == root.id))
          child.id: '${root.name} · ${child.name}',
      },
    };
  }

  Set<String> _selectableIds({required bool to}) {
    final sel = _selectableAccounts(to: to);
    return {
      for (final a in sel.ownAccounts) a.id,
      for (final b in sel.memberAccounts) b.accountId,
    };
  }

  String? _firstSelectableId({required bool to, String? excludeId}) {
    final sel = _selectableAccounts(to: to);
    for (final a in sel.ownAccounts) {
      if (a.id != excludeId) return a.id;
    }
    for (final b in sel.memberAccounts) {
      if (b.accountId != excludeId) return b.accountId;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final task = widget.existing;
    final tpl = task?.txnTemplate;
    _name = TextEditingController(text: task?.name);
    _amountCent = tpl?.amountCent;
    _type = tpl?.type ?? 'expense';
    // Initialize _ledgerId BEFORE selecting default accounts & categories!
    _ledgerId = task == null ? _ctrl.selectedLedger?.id : task.ledgerId;
    _accountId = task == null
        ? _firstSelectableId(to: false)
        : tpl?.accountId;
    _toId = tpl?.toAccountId;
    _categoryId = task == null ? _categories.keys.firstOrNull : tpl?.categoryId;
    _frequency = task?.rule.frequency ?? 'monthly';
    _month = task?.rule.monthOfYear ?? 1;
    _day =
        task?.rule.dayOfWeek ??
        task?.rule.dayOfMonth ??
        task?.rule.dayOfYearMonth ??
        1;
    _executionTime =
        task?.rule.executionTime ?? RecurringRule.defaultExecutionTime;
    _start = task?.startDate ?? _ctrl.todayBizDate;
    _end = task?.endDate;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _changeType(String type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _error = null;
      _ledgerId ??= _ctrl.selectedLedger?.id;
      final srcIds = _selectableIds(to: false);
      if (_accountId == null || !srcIds.contains(_accountId)) {
        _accountId = _firstSelectableId(to: false);
      }
      if (_transfer) {
        _categoryId = null;
        final dstIds = _selectableIds(to: true);
        if (_toId == null || _toId == _accountId || !dstIds.contains(_toId)) {
          _toId = _firstSelectableId(to: true, excludeId: _accountId);
        }
      } else {
        _categoryId = _categories.keys.firstOrNull;
      }
    });
  }

  Future<void> _account(bool to) async {
    final result = await RecordAccountPickerSheet.show(
      context,
      controller: _ctrl,
      title: to
          ? '选择转入账户'
          : _transfer
          ? '选择转出账户'
          : '选择账户',
      accounts: _selectableAccounts(to: to).ownAccounts,
      memberAccounts: _selectableAccounts(to: to).memberAccounts,
      initialAccountId: to ? _toId : _accountId,
      compact: true,
      emptyMessage: '当前账本暂无绑定账户，请先前往账本详情绑定账户',
      emptyActionLabel: '前往绑定账户',
      onEmptyAction: _ledgerId == null
          ? null
          : () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LedgerBoundAccountsScreen(
                    controller: _ctrl,
                    ledgerId: _ledgerId!,
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
    );
    if (mounted && result != null) {
      setState(() {
        // Choosing the other side swaps the pair, including when there are only two accounts.
        if (to) {
          if (result == _accountId) _accountId = _toId;
          _toId = result;
        } else {
          if (_transfer && result == _toId) _toId = _accountId;
          _accountId = result;
        }
        _error = null;
      });
    }
  }

  Future<void> _ledger() async {
    final picked = await RecordLedgerPickerSheet.show(
      context,
      controller: _ctrl,
      allowUnlinked: false,
      initialLedgerId: _ledgerId,
    );
    if (!mounted || picked == null || picked.ledgerId == _ledgerId) return;
    setState(() {
      _ledgerId = picked.ledgerId;
      final srcIds = _selectableIds(to: false);
      if (_accountId == null || !srcIds.contains(_accountId)) {
        _accountId = _firstSelectableId(to: false);
      }
      if (_transfer) {
        final dstIds = _selectableIds(to: true);
        if (_toId == null || _toId == _accountId || !dstIds.contains(_toId)) {
          _toId = _firstSelectableId(to: true, excludeId: _accountId);
        }
      }
      _categoryId = _transfer ? null : _categories.keys.firstOrNull;
      _error = null;
    });
  }

  Future<void> _category() async {
    final result = await showRecordChoiceSheet(
      context,
      title: '选择分类',
      options: _categories,
      selected: _categoryId,
      keyPrefix: 'recurring_category',
      showInitials: true,
    );
    if (mounted && result != null) setState(() => _categoryId = result);
  }

  Future<void> _pickFrequency() async {
    final value = await showRecordChoiceSheet(
      context,
      title: '重复周期',
      options: _frequencies,
      selected: _frequency,
      keyPrefix: 'frequency',
    );
    if (mounted && value != null && value != _frequency) {
      setState(() {
        _frequency = value;
        _month = 1;
        _day = 1;
      });
    }
  }

  Future<void> _pickAmount() async {
    FocusScope.of(context).unfocus();
    final picked = await CashewAmountKeypadSheet.show(
      context,
      sheetKey: const Key('recurring_amount_keypad_sheet'),
      closeKey: const Key('recurring_amount_keypad_close_btn'),
      displayKey: const Key('recurring_amount_keypad_display'),
      errorKey: const Key('recurring_amount_keypad_error'),
      confirmKey: const Key('recurring_amount_keypad_confirm_btn'),
      clearKey: const Key('recurring_amount_keypad_clear_btn'),
      initialCent: _amountCent,
    );
    if (mounted && picked != null) {
      setState(() {
        _amountCent = picked.cents;
        _error = null;
      });
    }
  }

  Future<void> _pickExecutionTime() async {
    FocusScope.of(context).unfocus();
    final picked = await _ExecutionTimeSheet.show(
      context,
      executionTime: _executionTime,
    );
    if (mounted && picked != null) {
      setState(() {
        _executionTime = picked;
        _error = null;
      });
    }
  }

  Future<void> _executionDay() async {
    final choice = await showCashewBottomSheet<({int month, int day})>(
      context: context,
      builder: (_) =>
          _ExecutionDaySheet(frequency: _frequency, month: _month, day: _day),
    );
    if (mounted && choice != null) {
      setState(() {
        _month = choice.month;
        _day = choice.day;
      });
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final cents = _amountCent;
    final srcIds = _selectableIds(to: false);
    final dstIds = _selectableIds(to: true);
    if (cents == null ||
        cents <= 0 ||
        cents > CashewMoneyFormat.maxSingleAmountCent ||
        !srcIds.contains(_accountId)) {
      setState(() => _error = '请填写有效金额并选择账户');
      return;
    }
    if (_transfer && (!dstIds.contains(_toId) || _toId == _accountId)) {
      setState(() => _error = '转账任务需选择两个不同的账户');
      return;
    }
    final hasLedger =
        _ledgerId != null &&
        _ledgerId!.isNotEmpty &&
        _ctrl.ledgers.any((l) => l.id == _ledgerId && l.deletedAt == null);
    if (!hasLedger) {
      setState(() => _error = _transfer ? '请选择归属账本' : '收支周期任务须选择账本与分类');
      return;
    }
    if (!_transfer && !_categories.containsKey(_categoryId)) {
      setState(() => _error = '收支周期任务须选择账本与分类');
      return;
    }
    if ((_frequency == 'monthly' || _frequency == 'yearly') &&
        (_day < 1 || _day > 28)) {
      setState(() => _error = '执行日期最多为 28 号');
      return;
    }
    final rule = RecurringRule(
      frequency: _frequency,
      dayOfWeek: _frequency == 'weekly' ? _day : null,
      dayOfMonth: _frequency == 'monthly' ? _day : null,
      monthOfYear: _frequency == 'yearly' ? _month : null,
      dayOfYearMonth: _frequency == 'yearly' ? _day : null,
      executionTime: _executionTime,
    );
    await _submit(
      () => _ctrl.saveRecurringTask(
        existingId: widget.existing?.id,
        name: _name.text,
        type: _type,
        amountCent: cents,
        accountId: _accountId!,
        toAccountId: _transfer ? _toId : null,
        ledgerId: _ledgerId,
        categoryId: _transfer ? null : _categoryId,
        note: widget.existing?.txnTemplate.note,
        rule: rule,
        startDate: _start,
        endDate: _end,
        enabled: widget.existing?.enabled ?? true,
      ),
    );
  }

  Future<void> _submit(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
      if (mounted) Navigator.pop(context);
    } on AccountStorageException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = '保存失败：$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '删除任务',
      message: '删除后不再生成新账单，历史账单不受影响。',
      confirmLabel: '确定',
      tone: CashewConfirmTone.destructive,
    );
    if (mounted && confirmed) {
      await _submit(() => _ctrl.deleteRecurringTask(widget.existing!.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ledger = _ctrl.ledgers
        .where((l) => l.id == _ledgerId && l.deletedAt == null)
        .firstOrNull;
    Widget row(String key, String label, String value, VoidCallback onTap) =>
        CashewFormRow(
          key: Key('recurring_$key'),
          label: label,
          child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            FocusScope.of(context).unfocus();
            onTap();
          },
        );
    return CashewTaskPage(
      title: widget.existing == null ? '新建周期任务' : '编辑周期任务',
      backKey: const Key('recurring_form_back_btn'),
      child: AbsorbPointer(
        absorbing: _busy,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              CashewSegmentedControl<String>(
                height: 40,
                segments: const [
                  (value: 'expense', label: '支出'),
                  (value: 'income', label: '收入'),
                  (value: 'transfer', label: '转账'),
                ],
                selected: _type,
                selectedColor: switch (_type) {
                  'expense' => colors.expense,
                  'income' => colors.income,
                  _ => colors.transfer,
                },
                onChanged: _changeType,
              ),
              CashewFormCard(
                children: [
                  CashewFormRow(
                    label: '任务名称',
                    child: CashewTaskNameField(
                      controller: _name,
                      fieldKey: const Key('recurring_name_input'),
                      hint: '例如：每月房租',
                    ),
                  ),
                  CashewFormRow(
                    key: const Key('recurring_amount_input'),
                    label: '金额（元）',
                    onTap: _pickAmount,
                    child: Text(
                      _amountCent == null
                          ? '请输入金额'
                          : CashewMoneyFormat.formatCents(_amountCent!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              CashewFormCard(
                children: [
                  row(
                    'account',
                    _transfer ? '转出账户' : '账户',
                    _ctrl.displayAccountName(_accountId, ledgerId: _ledgerId) ??
                        '请选择账户',
                    () => _account(false),
                  ),
                  if (_transfer)
                    row(
                      'to_account',
                      '转入账户',
                      _ctrl.displayAccountName(_toId, ledgerId: _ledgerId) ??
                          '请选择账户',
                      () => _account(true),
                    ),
                  row(
                    'ledger',
                    _transfer ? '归属账本' : '账本',
                    ledger?.name ?? '请选择账本',
                    _ledger,
                  ),
                  if (!_transfer)
                    row(
                      'category',
                      '分类',
                      _categories[_categoryId] ?? '请选择分类',
                      _category,
                    ),
                ],
              ),
              CashewFormCard(
                children: [
                  row(
                    'frequency',
                    '重复周期',
                    _frequencies[_frequency]!,
                    _pickFrequency,
                  ),
                  if (_frequency != 'daily')
                    row('execution_day', '执行日', switch (_frequency) {
                      'weekly' => '星期${_weekdays[_day - 1]}',
                      'yearly' => '$_month月$_day日',
                      _ => '$_day日',
                    }, _executionDay),
                  row(
                    'execution_time',
                    '执行时间',
                    _executionTime,
                    _pickExecutionTime,
                  ),
                  CashewDateRangeFields(
                    keyPrefix: 'recurring',
                    start: _start,
                    end: _end,
                    onChanged: (start, end) => setState(() {
                      _start = start;
                      _end = end;
                    }),
                  ),
                ],
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: CashewTypography.captionMedium(color: colors.expense),
                ),
              CashewPrimaryButton(
                key: const Key('recurring_save_btn'),
                label: '保存',
                fullWidth: true,
                minHeight: 48,
                borderRadius: 14,
                onPressed: _save,
                isLoading: _busy,
              ),
              if (widget.existing != null)
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: colors.surfaceCard,
                    foregroundColor: colors.expense,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _delete,
                  child: const Text('删除任务'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExecutionDaySheet extends StatefulWidget {
  const _ExecutionDaySheet({
    required this.frequency,
    required this.month,
    required this.day,
  });
  final String frequency;
  final int month, day;
  @override
  State<_ExecutionDaySheet> createState() => _ExecutionDaySheetState();
}

class _ExecutionDaySheetState extends State<_ExecutionDaySheet> {
  late int _month = widget.month.clamp(1, 12);
  late int _day = widget.day.clamp(1, _count);
  late final _monthController = FixedExtentScrollController(
    initialItem: _month - 1,
  );
  late final _dayController = FixedExtentScrollController(
    initialItem: _day - 1,
  );
  bool get _yearly => widget.frequency == 'yearly';
  bool get _weekly => widget.frequency == 'weekly';
  // Cap monthly and yearly execution day at 28 so every month has the date.
  int get _count => _weekly ? 7 : 28;
  @override
  void dispose() {
    _monthController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '选择执行日',
      showHandle: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('execution_confirm'),
            onPressed: () => Navigator.pop(context, (month: _month, day: _day)),
            child: const Text('确定'),
          ),
        ],
      ),
      child: Container(
        height: 224,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_yearly)
                  Flexible(
                    child: CashewWheelColumn(
                      controller: _monthController,
                      count: 12,
                      selected: _month,
                      label: (v) => '$v月',
                      onSelected: (v) => setState(() {
                        _month = v;
                        if (_day > _count) {
                          _day = _count;
                          _dayController.jumpToItem(_day - 1);
                        }
                      }),
                    ),
                  ),
                Flexible(
                  child: CashewWheelColumn(
                    controller: _dayController,
                    count: _count,
                    selected: _day,
                    label: (v) => _weekly ? '星期${_weekdays[v - 1]}' : '$v日',
                    onSelected: (v) => setState(() => _day = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExecutionTimeSheet extends StatefulWidget {
  const _ExecutionTimeSheet({required this.executionTime});
  final String executionTime;

  static Future<String?> show(
    BuildContext context, {
    required String executionTime,
  }) => showCashewBottomSheet<String>(
    context: context,
    builder: (_) => _ExecutionTimeSheet(executionTime: executionTime),
  );

  @override
  State<_ExecutionTimeSheet> createState() => _ExecutionTimeSheetState();
}

class _ExecutionTimeSheetState extends State<_ExecutionTimeSheet> {
  late int _hour;
  late int _minute;
  late final _hourController = FixedExtentScrollController(
    initialItem: _hour,
  );
  late final _minuteController = FixedExtentScrollController(
    initialItem: _minute,
  );

  @override
  void initState() {
    super.initState();
    final parts = widget.executionTime.split(':');
    _hour = int.tryParse(parts.first)?.clamp(0, 23) ?? 0;
    _minute =
        int.tryParse(parts.length > 1 ? parts[1] : '')?.clamp(0, 59) ?? 0;
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  String get _value =>
      '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '选择执行时间',
      showHandle: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('execution_time_confirm'),
            onPressed: () => Navigator.pop(context, _value),
            child: const Text('确定'),
          ),
        ],
      ),
      child: Container(
        height: 224,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: CashewWheelColumn(
                    controller: _hourController,
                    first: 0,
                    count: 24,
                    selected: _hour,
                    label: (v) => '${v.toString().padLeft(2, '0')}时',
                    onSelected: (v) => setState(() => _hour = v),
                  ),
                ),
                Flexible(
                  child: CashewWheelColumn(
                    controller: _minuteController,
                    first: 0,
                    count: 60,
                    selected: _minute,
                    label: (v) => '${v.toString().padLeft(2, '0')}分',
                    onSelected: (v) => setState(() => _minute = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

