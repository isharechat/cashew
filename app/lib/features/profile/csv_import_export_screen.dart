import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/contracts/contracts.dart';
import '../../core/domain/csv_codec_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';

/// Whether the CSV import shifts the opening balance along with the opening
/// effective date (§5.3).
enum CsvOpeningShiftMode {
  /// Only move the opening effective date; the opening balance stays as-is.
  keepOpening('仅前移生效日'),

  /// Move the effective date and adopt the server-computed opening balance so
  /// today's real balance is unchanged.
  adjustOpening('前移并调整期初');

  const CsvOpeningShiftMode(this.label);

  final String label;
}

enum _CsvTab { export, import }

enum _CsvImportStage { picker, precheck, openingDate, errors }

/// Two-way choice for the opening-date shift (§5.3).
class _OpeningShiftModeToggle extends StatelessWidget {
  const _OpeningShiftModeToggle({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final CsvOpeningShiftMode mode;
  final ValueChanged<CsvOpeningShiftMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Row(
      children: [
        for (final entry in CsvOpeningShiftMode.values) ...[
          Expanded(
            child: InkWell(
              key: Key('csv_opening_shift_mode_${entry.name}'),
              onTap: () => onChanged(entry),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: mode == entry
                      ? colors.brandSoftBg
                      : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: mode == entry
                        ? colors.brandText
                        : colors.borderHairline,
                  ),
                ),
                child: Text(
                  entry.label,
                  style: CashewTypography.labelMedium(
                    color: mode == entry ? colors.brandText : colors.ink,
                  ),
                ),
              ),
            ),
          ),
          if (entry != CsvOpeningShiftMode.values.last)
            const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class CsvImportExportScreen extends StatefulWidget {
  const CsvImportExportScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<CsvImportExportScreen> createState() => _CsvImportExportScreenState();
}

class _CsvImportExportScreenState extends State<CsvImportExportScreen> {
  _CsvTab _tab = _CsvTab.export;
  _CsvImportStage _importStage = _CsvImportStage.picker;
  String? _selectedLedgerId;
  bool _personalTransfersOnly = false;
  String? _exportedCsv;
  int _exportedRowCount = 0;
  int _exportedByteLength = 0;
  String _exportedPreviewText = '';

  /// Whether the exported CSV came from the server's authoritative endpoint.
  bool _exportIsAuthoritative = false;

  /// §5.3: whether the opening-date shift also adjusts the opening balance.
  CsvOpeningShiftMode _openingShiftMode = CsvOpeningShiftMode.adjustOpening;
  String _importCsv = '';
  int _importRowCount = 0;
  CsvServerPrecheckResult? _serverPrecheck;
  (String csv, bool personalOnly, String? ledgerId)? _boundPrecheckTuple;
  bool _confirmUnkeyed = false;
  bool _applyOpeningShift = false;
  bool _busy = false;
  String? _statusMessage;
  String? _selectedFileName;
  int? _selectedFileBytes;

  @override
  void initState() {
    super.initState();
    _selectedLedgerId = widget.controller.selectedLedger?.id;
  }

  LocalLedger? get _selectedLedger {
    for (final ledger in widget.controller.ledgers) {
      if (ledger.id == _selectedLedgerId) return ledger;
    }
    return widget.controller.selectedLedger;
  }

  (String, bool, String?) _currentImportTuple() => (
    _importCsv,
    _personalTransfersOnly,
    _personalTransfersOnly
        ? null
        : (_selectedLedgerId ?? widget.controller.selectedLedger?.id),
  );

  void _invalidatePrecheck() {
    _serverPrecheck = null;
    _boundPrecheckTuple = null;
    _confirmUnkeyed = false;
    _applyOpeningShift = false;
  }

  bool get _precheckMatchesCurrentInput =>
      _serverPrecheck != null && _boundPrecheckTuple == _currentImportTuple();

  bool get _canCommitNow {
    final pre = _serverPrecheck;
    if (!_precheckMatchesCurrentInput || pre == null || !pre.canImport) {
      return false;
    }
    if (pre.requiresUnkeyedConfirmation && !_confirmUnkeyed) {
      return false;
    }
    if (pre.openingDateWarnings.isNotEmpty && !_applyOpeningShift) {
      return false;
    }
    return !_busy;
  }

  void _setExportedCsv(String? csv) {
    _exportedCsv = csv;
    if (csv == null) {
      _exportedRowCount = 0;
      _exportedByteLength = 0;
      _exportedPreviewText = '';
    } else {
      _exportedRowCount = _dataRowCount(csv);
      _exportedByteLength = utf8.encode(csv).length;
      _exportedPreviewText = _buildTruncatedPreview(csv);
    }
  }

  void _setImportCsv(String csv, {int? precomputedRowCount}) {
    _importCsv = csv;
    _importRowCount = precomputedRowCount ?? (csv.isEmpty ? 0 : _dataRowCount(csv));
  }

  Future<void> _runExport() async {
    final scope = (_personalTransfersOnly, _selectedLedgerId);
    setState(() {
      _setExportedCsv(null);
      _busy = true;
      _statusMessage = '正在联网导出服务端权威 CSV...';
    });
    try {
      final result = await widget.controller.exportCsvOnline(
        ledgerId: _personalTransfersOnly ? null : _selectedLedgerId,
        personalTransfersOnly: _personalTransfersOnly,
      );
      if (!mounted || scope != (_personalTransfersOnly, _selectedLedgerId)) {
        return;
      }
      setState(() {
        _setExportedCsv(result.csv);
        _exportIsAuthoritative = result.isServerAuthoritative;
        _statusMessage = result.isServerAuthoritative
            ? '已导出服务器上的最新记录，本机未同步的修改不在文件中'
            : '已生成本机离线快照';
      });
    } catch (_) {
      if (!mounted || scope != (_personalTransfersOnly, _selectedLedgerId)) {
        return;
      }
      setState(() => _statusMessage = '导出失败，请检查账本权限和服务器连接');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCsvFile() async {
    if (_busy) return;
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择 CSV 文件',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      if (!mounted || picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final csv = utf8
          .decode(bytes, allowMalformed: false)
          .replaceFirst('\uFEFF', '');
      final dataRows = _dataRowCount(csv);
      if (csv.trim().isEmpty) {
        setState(() => _statusMessage = 'CSV 文件为空，请选择包含标准 14 列表头的文件');
        return;
      }
      if (dataRows > _maxCsvRows) {
        setState(
          () => _statusMessage = '单次最多导入 $_maxCsvRows 行数据，当前文件有 $dataRows 行',
        );
        return;
      }

      setState(() {
        _setImportCsv(csv, precomputedRowCount: dataRows);
        _selectedFileName = picked.name;
        _selectedFileBytes = bytes.length;
        _importStage = _CsvImportStage.picker;
        _invalidatePrecheck();
        _statusMessage = null;
      });
    } on FormatException {
      if (!mounted) return;
      setState(() => _statusMessage = '文件不是有效的 UTF-8 CSV，请另存为 UTF-8 后重试');
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '读取 CSV 文件失败：$e');
    }
  }

  Future<void> _runPreflight() async {
    final tuple = _currentImportTuple();
    final targetLedger = tuple.$3;
    if (!tuple.$2 && targetLedger == null) {
      setState(() => _statusMessage = '请先选择目标账本');
      return;
    }
    if (tuple.$1.trim().isEmpty) {
      setState(() {
        _invalidatePrecheck();
        _statusMessage = '请先选择 CSV 文件或粘贴 CSV 内容';
      });
      return;
    }
    if (_dataRowCount(tuple.$1) > _maxCsvRows) {
      setState(() => _statusMessage = '单次最多导入 $_maxCsvRows 行数据');
      return;
    }
    setState(() {
      _busy = true;
      _tab = _CsvTab.import;
      _invalidatePrecheck();
      _statusMessage = '正在联网执行服务端权威预检...';
    });
    try {
      final res = await widget.controller.precheckCsvOnline(
        csvText: tuple.$1,
        targetLedgerId: targetLedger,
        personalTransfersOnly: tuple.$2,
      );
      if (!mounted) return;
      // Only bind result if user hasn't modified inputs while request was in flight.
      if (_currentImportTuple() != tuple) return;
      setState(() {
        _serverPrecheck = res;
        _boundPrecheckTuple = tuple;
        _confirmUnkeyed = false;
        _applyOpeningShift = false;
        _importStage = res.hasErrors || !res.canImport
            ? _CsvImportStage.errors
            : res.openingDateWarnings.isNotEmpty
            ? _CsvImportStage.openingDate
            : _CsvImportStage.precheck;
        if (!res.canImport) {
          _statusMessage = '服务端预检发现 ${res.errorCount} 个错误，已拦截提交';
        } else if (res.openingDateWarnings.isNotEmpty) {
          _statusMessage =
              '服务端预检可导入 ${res.insertableRows} 行（跳过重复 ${res.skippedDuplicates} 行），但有 ${res.openingDateWarnings.length} 个账户需确认前移期初生效日';
        } else if (res.requiresUnkeyedConfirmation) {
          _statusMessage =
              '服务端预检可导入 ${res.insertableRows} 行（含 ${res.unkeyedRowCount} 行无 import_source_id，请勾选确认后提交）';
        } else {
          _statusMessage =
              '服务端预检通过：可导入 ${res.insertableRows} 行，跳过重复 ${res.skippedDuplicates} 行';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _invalidatePrecheck();
        _importStage = _CsvImportStage.picker;
        _statusMessage = '服务端预检失败（CSV 导入需联网完成权威校验）：$e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _commitImport() async {
    final pre = _serverPrecheck;
    final tuple = _currentImportTuple();
    if (!_canCommitNow || pre == null || _boundPrecheckTuple != tuple) return;

    final adjustments = _applyOpeningShift
        ? [
            for (final w in pre.openingDateWarnings)
              {
                'account_id': w.accountId,
                'new_opening_effective_date': w.earliestImportBizDate,
                // §5.3: 'adjust' keeps today's real balance unchanged by using
                // the server-computed suggestion; 'keep' leaves the opening
                // balance untouched (the server validates both branches).
                'new_opening_balance_cent':
                    _openingShiftMode == CsvOpeningShiftMode.adjustOpening
                    ? w.suggestedOpeningBalanceCent
                    : w.currentOpeningBalanceCent,
              },
          ]
        : null;

    setState(() => _busy = true);
    try {
      final outcome = await widget.controller.commitCsvImport(
        serverPrecheck: pre,
        targetLedgerId: tuple.$3,
        rawCsvText: tuple.$1,
        personalTransfersOnly: tuple.$2,
        confirmUnkeyedFingerprint: _confirmUnkeyed,
        openingDateAdjustments: adjustments,
      );
      if (!mounted) return;
      setState(() {
        _invalidatePrecheck();
        _setImportCsv('');
        _selectedFileName = null;
        _selectedFileBytes = null;
        _importStage = _CsvImportStage.picker;
        _statusMessage = outcome.localSynced
            ? '服务端已提交并同步本机：成功导入 ${outcome.count} 笔账单'
            : '服务端已导入 ${outcome.count} 笔账单，但本机同步暂未完成（${outcome.syncErrorMessage ?? '请稍后手动同步'}）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '导入失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetImportToPicker() {
    setState(() {
      _importStage = _CsvImportStage.picker;
      _selectedFileName = null;
      _selectedFileBytes = null;
      _setImportCsv('');
      _invalidatePrecheck();
      _statusMessage = null;
    });
  }

  void _selectTab(_CsvTab tab) {
    if (_busy || tab == _tab) return;
    setState(() {
      _tab = tab;
      _statusMessage = null;
    });
  }

  void _setScope(bool personalTransfersOnly) {
    if (_personalTransfersOnly == personalTransfersOnly) return;
    setState(() {
      _personalTransfersOnly = personalTransfersOnly;
      _setExportedCsv(null);
      _statusMessage = null;
      _importStage = _CsvImportStage.picker;
      _invalidatePrecheck();
    });
  }

  Future<void> _chooseLedger() async {
    final selected = await showCashewBottomSheet<String>(
      context: context,
      builder: (sheetContext) => CashewBottomSheetShell(
        title: '选择目标账本',
        onClose: () => Navigator.of(sheetContext).pop(),
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final ledger in widget.controller.ledgers)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(ledger.name),
                subtitle: Text(
                  ledger.role == 'owner' ? '所有者 · 可导入' : '成员 · 仅可导出',
                  style: CashewTypography.caption(
                    color: context.cashewColors.ink3,
                  ),
                ),
                trailing: ledger.id == _selectedLedgerId
                    ? Icon(
                        Icons.check_rounded,
                        color: context.cashewColors.brandText,
                      )
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(ledger.id),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null || selected == _selectedLedgerId) return;
    setState(() {
      _selectedLedgerId = selected;
      _setExportedCsv(null);
      _statusMessage = null;
      _invalidatePrecheck();
      _importStage = _CsvImportStage.picker;
    });
  }

  Future<void> _copyText(String text, {String message = '已复制'}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String get _exportFileName {
    final base = _personalTransfersOnly
        ? '个人转账'
        : (_selectedLedger?.name ?? '账本流水');
    final date = widget.controller.todayBizDate.replaceAll('-', '');
    return '${base}_$date.csv';
  }

  Future<void> _saveCsv(String csv, String fileName) async {
    try {
      final location = await FilePicker.saveFile(
        dialogTitle: '保存 CSV 文件',
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(csv)),
        mimeType: 'text/csv',
      );
      if (!mounted || location == null) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已保存 CSV：${location.path}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存 CSV 失败：$e')));
    }
  }

  Future<void> _shareExport() async {
    final csv = _exportedCsv;
    if (csv == null) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv')],
          fileNameOverrides: [_exportFileName],
          downloadFallbackEnabled: true,
        ),
      );
    } catch (_) {
      await _saveCsv(csv, _exportFileName);
    }
  }

  Future<void> _openPasteSheet() async {
    final csv = await showCashewBottomSheet<String>(
      context: context,
      builder: (_) => _CsvPasteSheet(_importCsv, _targetLabel),
    );
    if (!mounted || csv == null) return;
    _setImportCsv(csv);
    _selectedFileName = null;
    _selectedFileBytes = null;
    await _runPreflight();
  }

  Future<void> _openFormatGuide() {
    final colors = context.cashewColors;
    return showCashewHelpSheet(
      context: context,
      title: 'CSV 格式与安全说明',
      trailing: TextButton(
        onPressed: () =>
            _copyText(CsvCodecEngine.headers.join(','), message: '已复制 14 列表头'),
        child: const Text('复制表头'),
      ),
      leadingContent: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(CashewRadius.card),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '标准 14 列表头（RFC 4180 · UTF-8）',
              style: CashewTypography.cjk(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colors.ink,
                height: 20 / 14,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final header in const [
                  '金额',
                  '业务日期',
                  '业务时间',
                  '类型',
                  '关联/转出账户',
                  '转入账户',
                  '挂靠账本',
                  '分类路径',
                  '退款原单标识',
                  '存钱计划',
                  '备注',
                  '来源',
                  'import_source_id',
                  'linked_ledger_id',
                ])
                  _guideChip(header, colors),
              ],
            ),
          ],
        ),
      ),
      items: const [
        CashewHelpItem(
          icon: Icons.sync_rounded,
          title: '往返幂等防重',
          description: 'import_source_id 用于唯一标识；无标识行需要确认按内容指纹去重。',
        ),
        CashewHelpItem(
          icon: Icons.account_tree_rounded,
          title: '分类路径转义',
          description: r'分类路径中的 / 与 \ 会按 RFC 4180 转义，还原后再匹配两级分类。',
        ),
        CashewHelpItem(
          icon: Icons.shield_rounded,
          title: '公式注入与脱敏',
          description: '导出会防护表格公式注入；共享账本中他人私有账户与存钱计划会置空。',
        ),
        CashewHelpItem(
          icon: Icons.lock_outline_rounded,
          title: '权限与上限',
          description: '导入仅限账本所有者；服务端预检通过后整批一次写入，最多 5,000 行。',
        ),
      ],
      footer: Row(
        children: [
          Expanded(
            child: CashewSecondaryButton(
              label: '下载空白模板',
              onPressed: () => _saveCsv(
                '${CsvCodecEngine.headers.join(',')}\n',
                'cashew_csv_template.csv',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: CashewPrimaryButton(
              label: '复制 14 列表头',
              onPressed: () => _copyText(
                CsvCodecEngine.headers.join(','),
                message: '已复制 14 列表头',
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _targetLabel {
    if (_personalTransfersOnly) return '个人转账';
    return _selectedLedger?.name ?? '目标账本';
  }

  String _fileSizeLabel(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  Widget _badge(String text, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: CashewTypography.meta(color: foreground)
            .copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildScopeSelector(CashewColors colors) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.segmentedTrack,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _scopeTab(
              key: const Key('csv_mode_ledger'),
              label: '账本流水',
              selected: !_personalTransfersOnly,
              colors: colors,
              onTap: () => _setScope(false),
            ),
          ),
          Expanded(
            child: _scopeTab(
              key: const Key('csv_mode_personal'),
              label: '个人转账',
              selected: _personalTransfersOnly,
              colors: colors,
              onTap: () => _setScope(true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scopeTab({
    required Key key,
    required String label,
    required bool selected,
    required CashewColors colors,
    required VoidCallback onTap,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? colors.surfaceCard : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: colors.shadowAmbient,
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Center(
          child: Text(
            label,
            style:
                CashewTypography.labelMedium(
                  color: selected ? colors.ink : colors.ink3,
                ).copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildLedgerPicker(CashewColors colors, {required String label}) {
    final ledger = _selectedLedger;
    return InkWell(
      key: const Key('csv_ledger_picker'),
      onTap: widget.controller.ledgers.isEmpty ? null : _chooseLedger,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: CashewTypography.meta(color: colors.ink3)),
                  const SizedBox(height: 3),
                  Text(
                    ledger?.name ?? '选择账本',
                    style: CashewTypography.body(color: colors.ink),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.ink3),
          ],
        ),
      ),
    );
  }

  Widget _buildExportView(CashewColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CashewGlassCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '导出范围',
                      style: CashewTypography.drawerTitle(color: colors.ink),
                    ),
                  ),
                  _badge('权威同步', colors.incomeSoftBg, colors.income),
                ],
              ),
              const SizedBox(height: 12),
              _buildScopeSelector(colors),
              if (!_personalTransfersOnly &&
                  widget.controller.ledgers.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildLedgerPicker(colors, label: '选择账本'),
              ],
              const SizedBox(height: 12),
              Text(
                '导出服务器上最新已同步的全部未删记录（RFC 4180 UTF-8）。',
                style: CashewTypography.caption(color: colors.ink2),
              ),
              const SizedBox(height: 3),
              Text(
                '共享账本他人私有账户与存钱计划自动脱敏置空，并启用公式注入防护。',
                style: CashewTypography.caption(color: colors.ink2),
              ),
              const SizedBox(height: 14),
              CashewPrimaryButton(
                key: const Key('csv_export_btn'),
                label: _busy ? '生成中...' : '生成并导出 CSV',
                isLoading: _busy,
                fullWidth: true,
                borderRadius: 14,
                onPressed:
                    _busy ||
                        (!_personalTransfersOnly && _selectedLedgerId == null)
                    ? null
                    : _runExport,
              ),
            ],
          ),
        ),
        if (_exportedCsv != null) ...[
          const SizedBox(height: 12),
          _buildExportResult(colors),
        ],
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          _buildStatus(colors),
        ],
      ],
    );
  }

  Widget _buildExportResult(CashewColors colors) {
    final csv = _exportedCsv!;
    return CashewGlassCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '导出结果',
                  style: CashewTypography.drawerTitle(color: colors.ink),
                ),
              ),
              _badge('已就绪', colors.incomeSoftBg, colors.income),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _exportFileName,
            style: CashewTypography.body(color: colors.ink),
          ),
          Text(
            '$_exportedRowCount 笔流水 · ${_fileSizeLabel(_exportedByteLength)} · 刚刚生成',
            style: CashewTypography.meta(color: colors.ink3),
          ),
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(maxHeight: 132),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                _exportedPreviewText,
                key: const Key('csv_export_preview'),
                style: CashewTypography.numeric(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: colors.ink2,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: CashewSecondaryButton(
                  label: '复制文本',
                  onPressed: () => _copyText(csv, message: '已复制 CSV 文本'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CashewPrimaryButton(
                  label: '分享 / 保存文件',
                  borderRadius: 14,
                  onPressed: _shareExport,
                ),
              ),
            ],
          ),
          if (!_exportIsAuthoritative) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('csv_export_offline_warning'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.expenseSoftBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '离线快照仅包含本机记录，可能缺少最新同步内容和退款原单信息。',
                style: CashewTypography.caption(color: colors.expense),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'CSV 用于数据迁移与表格查看，不替代完整数据库备份。',
            style: CashewTypography.meta(color: colors.ink3),
          ),
        ],
      ),
    );
  }

  Widget _buildImportView(CashewColors colors) {
    final ledger = _selectedLedger;
    final canImport = _personalTransfersOnly || ledger?.role == 'owner';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_importStage == _CsvImportStage.picker) ...[
          CashewGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '导入目标',
                        style: CashewTypography.drawerTitle(color: colors.ink),
                      ),
                    ),
                    _badge(
                      canImport ? '仅所有者可导入' : '当前成员不可导入',
                      canImport ? colors.brandSoftBg : colors.expenseSoftBg,
                      canImport ? colors.brandText : colors.expense,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildScopeSelector(colors),
                if (!_personalTransfersOnly &&
                    widget.controller.ledgers.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildLedgerPicker(colors, label: '目标账本'),
                ],
                const SizedBox(height: 12),
                CashewGlassCard(
                  key: const Key('csv_file_picker'),
                  padding: const EdgeInsets.all(12),
                  borderRadius: 16,
                  backgroundColor: colors.surfaceSubtle,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.upload_file_rounded,
                            color: colors.brandText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '选择 CSV 文件',
                              style: CashewTypography.drawerTitle(
                                color: colors.ink,
                              ),
                            ),
                          ),
                          Text(
                            '单文件 ≤ 5,000 行',
                            style: CashewTypography.meta(color: colors.ink3),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickCsvFile,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 18,
                            horizontal: 12,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.brandText),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.folder_open_rounded,
                                color: colors.brandText,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _selectedFileName == null
                                    ? '点击从文件 / iCloud 选择 .csv'
                                    : _selectedFileName!,
                                style: CashewTypography.body(color: colors.ink),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _selectedFileName == null
                                    ? '支持 UTF-8 / BOM 与标准 14 列表头'
                                    : '$_importRowCount 行数据 · ${_fileSizeLabel(_selectedFileBytes)}',
                                style: CashewTypography.meta(
                                  color: colors.ink3,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_selectedFileName != null) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _pickCsvFile,
                            child: const Text('重选'),
                          ),
                        ),
                      ],
                      const Divider(height: 20),
                      InkWell(
                        key: const Key('csv_paste_entry'),
                        onTap: _busy || !canImport ? null : _openPasteSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.content_paste_rounded,
                                color: colors.ink2,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '或粘贴 CSV 文本',
                                  style: CashewTypography.body(
                                    color: colors.ink,
                                  ),
                                ),
                              ),
                              Text(
                                '手动输入 ›',
                                style: CashewTypography.caption(
                                  color: colors.brandText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        key: const Key('csv_format_guide'),
                        onTap: _openFormatGuide,
                        child: Row(
                          children: [
                            Icon(
                              Icons.help_outline_rounded,
                              color: colors.ink3,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '标准 14 列格式与安全说明',
                                style: CashewTypography.caption(
                                  color: colors.ink2,
                                ),
                              ),
                            ),
                            Text(
                              '查看 ›',
                              style: CashewTypography.caption(
                                color: colors.brandText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                CashewPrimaryButton(
                  key: const Key('csv_preflight_btn'),
                  label: _busy ? '预检中...' : '开始联网预检',
                  isLoading: _busy,
                  fullWidth: true,
                  borderRadius: 14,
                  onPressed: _busy || !canImport ? null : _runPreflight,
                ),
                const SizedBox(height: 8),
                Text(
                  '导入前由服务端校验引用、去重与期初日期，通过后再一次写入。',
                  style: CashewTypography.meta(color: colors.ink3),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ] else if (_importStage == _CsvImportStage.precheck) ...[
          _buildPrecheckSummary(colors),
        ] else if (_importStage == _CsvImportStage.openingDate) ...[
          _buildOpeningDateSummary(colors),
        ] else ...[
          _buildPrecheckErrors(colors),
        ],
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          _buildStatus(colors),
        ],
      ],
    );
  }

  Widget _buildPrecheckSummary(CashewColors colors) {
    final pre = _serverPrecheck!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildScopeSelector(colors),
        const SizedBox(height: 10),
        _buildStageTarget(colors),
        const SizedBox(height: 10),
        CashewGlassCard(
          key: const Key('csv_precheck_summary_card'),
          padding: const EdgeInsets.all(16),
          borderRadius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedFileName ?? '手动粘贴的 CSV 文本',
                      style: CashewTypography.drawerTitle(color: colors.ink),
                    ),
                  ),
                  _badge('预检通过', colors.incomeSoftBg, colors.income),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '导入目标：$_targetLabel（${_personalTransfersOnly ? '个人转账' : '账本流水'}）',
                style: CashewTypography.meta(color: colors.ink3),
              ),
              const SizedBox(height: 14),
              _buildPrecheckStats(colors, pre),
              const SizedBox(height: 14),
              Text(
                '服务端核验结果',
                style: CashewTypography.labelMedium(color: colors.ink),
              ),
              const SizedBox(height: 8),
              _checkLine(
                colors,
                Icons.check_circle_rounded,
                '账户、两级分类与存钱计划引用全部有效',
              ),
              _checkLine(
                colors,
                Icons.check_circle_rounded,
                '${pre.skippedDuplicates} 笔同唯一标识且全字段一致的历史记录将自动跳过',
              ),
              if (pre.openingDateWarnings.isEmpty)
                _checkLine(
                  colors,
                  Icons.check_circle_rounded,
                  '记录顺序与退款依赖关系已由服务端校验',
                ),
              if (pre.requiresUnkeyedConfirmation) ...[
                const SizedBox(height: 10),
                _buildUnkeyedConfirmation(colors, pre),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildImportActions(colors, pre),
      ],
    );
  }

  Widget _buildOpeningDateSummary(CashewColors colors) {
    final pre = _serverPrecheck!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildScopeSelector(colors),
        const SizedBox(height: 10),
        _buildStageTarget(colors),
        const SizedBox(height: 10),
        CashewGlassCard(
          key: const Key('csv_opening_warnings_box'),
          padding: const EdgeInsets.all(16),
          borderRadius: 18,
          backgroundColor: colors.pendingSoftBg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedFileName ?? '手动粘贴的 CSV 文本',
                      style: CashewTypography.drawerTitle(color: colors.ink),
                    ),
                  ),
                  _badge('需确认', colors.pendingSoftBg, colors.pending),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '新增 ${pre.insertableRows} · 跳过 ${pre.skippedDuplicates}',
                style: CashewTypography.meta(color: colors.ink3),
              ),
              const SizedBox(height: 12),
              Text(
                '检测到 ${pre.openingDateWarnings.length} 个账户存在早于当前期初生效日的导入记录',
                style: CashewTypography.labelMedium(color: colors.pending),
              ),
              const SizedBox(height: 10),
              for (final w in pre.openingDateWarnings) ...[
                _openingWarning(colors, w),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 4),
              _OpeningShiftModeToggle(
                key: const Key('csv_opening_shift_mode'),
                mode: _openingShiftMode,
                onChanged: (mode) => setState(() => _openingShiftMode = mode),
              ),
              if (pre.requiresUnkeyedConfirmation)
                _buildUnkeyedConfirmation(colors, pre),
              const SizedBox(height: 4),
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  key: const Key('csv_opening_shift_checkbox'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _applyOpeningShift,
                  onChanged: (value) =>
                      setState(() => _applyOpeningShift = value ?? false),
                  title: Text(
                    '我已核对前后余额变化，同意前移期初生效日',
                    style: CashewTypography.caption(color: colors.ink),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildImportActions(colors, pre),
      ],
    );
  }

  Widget _openingWarning(CashewColors colors, CsvOpeningDateWarning warning) {
    final lines = warning.affectedLineNumbers.take(5).join('、');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceCard.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.pending.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  warning.accountName,
                  style: CashewTypography.labelMedium(color: colors.ink),
                ),
              ),
              _badge('期初预警', colors.pendingSoftBg, colors.pending),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '涉及第 $lines 行（共 ${warning.affectedLineNumbers.length} 笔）',
            style: CashewTypography.caption(color: colors.ink2),
          ),
          Text(
            '期初生效日需前移：${warning.currentOpeningEffectiveDate} → ${warning.earliestImportBizDate}',
            style: CashewTypography.captionMedium(color: colors.pending),
          ),
          const SizedBox(height: 8),
          _balanceLine(
            colors,
            '当前余额',
            warning.balanceBeforeShiftCent,
            colors.ink,
          ),
          _balanceLine(
            colors,
            '仅前移生效日后余额',
            warning.balanceIfKeepOpeningCent,
            colors.ink2,
          ),
          _balanceLine(
            colors,
            '前移并调整期初（抵消期初日前的记录）：建议期初',
            warning.suggestedOpeningBalanceCent,
            colors.brandText,
          ),
        ],
      ),
    );
  }

  Widget _balanceLine(
    CashewColors colors,
    String label,
    int cents,
    Color color,
  ) {
    return Text(
      '$label：${CashewMoneyFormat.formatCents(cents)}',
      style: CashewTypography.caption(color: color),
    );
  }

  Widget _buildPrecheckErrors(CashewColors colors) {
    final pre = _serverPrecheck;
    final issues = pre?.issues ?? const <CsvLineError>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildScopeSelector(colors),
        const SizedBox(height: 10),
        _buildStageTarget(colors),
        const SizedBox(height: 10),
        CashewGlassCard(
          key: const Key('csv_precheck_errors_card'),
          padding: const EdgeInsets.all(16),
          borderRadius: 18,
          backgroundColor: colors.expenseSoftBg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: colors.expense),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '发现 ${pre?.errorCount ?? issues.length} 处错误，已拦截本次导入',
                      style: CashewTypography.drawerTitle(
                        color: colors.expense,
                      ),
                    ),
                  ),
                  _badge('已拦截', colors.expenseSoftBg, colors.expense),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '修正原 CSV 后重新预检即可，本次不会写入任何账单记录。',
                style: CashewTypography.caption(color: colors.ink2),
              ),
              const SizedBox(height: 12),
              if (pre != null) _buildPrecheckStats(colors, pre),
              const SizedBox(height: 12),
              Text(
                '错误明细（按行号定位）',
                style: CashewTypography.labelMedium(color: colors.ink),
              ),
              const SizedBox(height: 6),
              for (final issue in issues) ...[
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: colors.borderHairline),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '第 ${issue.lineNumber} 行 · ${issue.field ?? issue.errorCode}',
                        style: CashewTypography.captionMedium(
                          color: colors.expense,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        issue.message,
                        style: CashewTypography.caption(color: colors.ink2),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CashewSecondaryButton(
                label: '复制错误明细',
                onPressed: issues.isEmpty
                    ? null
                    : () => _copyText(
                        issues
                            .map(
                              (issue) =>
                                  '第 ${issue.lineNumber} 行 ${issue.field ?? issue.errorCode.wireValue}：${issue.message}',
                            )
                            .join('\n'),
                        message: '已复制错误明细',
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CashewPrimaryButton(
                label: '重新选择文件',
                borderRadius: 14,
                onPressed: _resetImportToPicker,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPrecheckStats(CashewColors colors, CsvServerPrecheckResult pre) {
    return Row(
      children: [
        Expanded(child: _statCell(colors, '总行数', '${pre.totalRows}')),
        Expanded(child: _statCell(colors, '新增导入', '${pre.insertableRows}')),
        Expanded(child: _statCell(colors, '跳过重复', '${pre.skippedDuplicates}')),
      ],
    );
  }

  Widget _statCell(CashewColors colors, String label, String value) {
    return Column(
      children: [
        Text(value, style: CashewTypography.cardAmount(color: colors.ink)),
        const SizedBox(height: 2),
        Text(label, style: CashewTypography.meta(color: colors.ink3)),
      ],
    );
  }

  Widget _checkLine(CashewColors colors, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: colors.income),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: CashewTypography.caption(color: colors.ink2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnkeyedConfirmation(
    CashewColors colors,
    CsvServerPrecheckResult pre,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.pendingSoftBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.pending.withValues(alpha: .35)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: CheckboxListTile(
          key: const Key('csv_unkeyed_confirm_checkbox'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: _confirmUnkeyed,
          onChanged: (value) =>
              setState(() => _confirmUnkeyed = value ?? false),
          title: Text(
            '我已确认按行内容指纹去重导入这 ${pre.unkeyedRowCount} 行',
            style: CashewTypography.caption(color: colors.ink),
          ),
          controlAffinity: ListTileControlAffinity.leading,
        ),
      ),
    );
  }

  Widget _buildImportActions(CashewColors colors, CsvServerPrecheckResult pre) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: CashewSecondaryButton(
                label: _importStage == _CsvImportStage.openingDate
                    ? '返回'
                    : '重新选择',
                onPressed: _busy ? null : _resetImportToPicker,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CashewPrimaryButton(
                key: const Key('csv_commit_btn'),
                label: '确认导入 ${pre.insertableRows} 笔',
                borderRadius: 14,
                onPressed: _canCommitNow ? _commitImport : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '确认后整批一次性写入，如遇异常自动全部回滚并同步刷新余额。',
          style: CashewTypography.meta(color: colors.ink3),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildStageTarget(CashewColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          Text('导入目标', style: CashewTypography.meta(color: colors.ink3)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: _personalTransfersOnly ? null : _chooseLedger,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _targetLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.body(color: colors.ink),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colors.ink3,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatus(CashewColors colors) {
    return Text(
      _statusMessage!,
      key: const Key('csv_status_message'),
      style: CashewTypography.captionMedium(
        color: _serverPrecheck?.hasErrors == true
            ? colors.expense
            : colors.income,
      ),
    );
  }

  Widget _guideChip(String text, CashewColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colors.brandSoftBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: CashewTypography.meta(color: colors.brandText)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final preview =
        _tab == _CsvTab.import && _importStage != _CsvImportStage.picker;
    return PopScope(
      canPop: !preview,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && preview && !_busy) _resetImportToPicker();
      },
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(gradient: colors.canvasGradient),
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                CashewBackTitleRow(
                  backKey: const Key('csv_back_btn'),
                  title: preview ? '导入预检' : 'CSV 导入导出',
                  trailing: CashewHeaderIconButton(
                    icon: Icons.question_mark_rounded,
                    onTap: _openFormatGuide,
                    tooltip: 'CSV 格式与安全说明',
                    size: 40,
                    iconSize: 18,
                  ),
                  titleStyle: CashewTypography.pageTitle(color: colors.ink),
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(height: 16),
                if (!preview)
                  Container(
                    height: 40,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colors.segmentedTrack,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _scopeTab(
                            key: const Key('csv_tab_export'),
                            label: '导出 CSV',
                            selected: _tab == _CsvTab.export,
                            colors: colors,
                            onTap: () => _selectTab(_CsvTab.export),
                          ),
                        ),
                        Expanded(
                          child: _scopeTab(
                            key: const Key('csv_tab_import'),
                            label: '导入 CSV',
                            selected: _tab == _CsvTab.import,
                            colors: colors,
                            onTap: () => _selectTab(_CsvTab.import),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (_tab == _CsvTab.export)
                  _buildExportView(colors)
                else
                  _buildImportView(colors),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _maxCsvRows = 5000;
const _maxPreviewLines = 50;

String _buildTruncatedPreview(String csv) {
  final lines = const LineSplitter().convert(csv);
  if (lines.length <= _maxPreviewLines) return csv;
  final remaining = lines.length - _maxPreviewLines;
  return '${lines.take(_maxPreviewLines).join('\n')}\n… 其余 $remaining 行已省略（复制文本或保存文件包含完整内容）';
}

// Count logical records, including quoted multiline notes. A doubled quote
// toggles twice, so it leaves the field state unchanged (RFC 4180).
int _dataRowCount(String csv) {
  var quoted = false;
  var hasData = false;
  var records = 0;
  for (var i = 0; i < csv.length; i++) {
    final code = csv.codeUnitAt(i);
    if (code == 34) quoted = !quoted;
    if (!quoted && (code == 10 || code == 13)) {
      if (hasData) records++;
      hasData = false;
    } else if (code > 32 && code != 0xfeff) {
      hasData = true;
    }
  }
  if (hasData) records++;
  return records > 0 ? records - 1 : 0;
}

class _CsvPasteSheet extends StatefulWidget {
  const _CsvPasteSheet(this.initialText, this.target);
  final String initialText;
  final String target;

  @override
  State<_CsvPasteSheet> createState() => _CsvPasteSheetState();
}

class _CsvPasteSheetState extends State<_CsvPasteSheet> {
  late final _draft = TextEditingController(text: widget.initialText);
  late int _rowCount = _dataRowCount(widget.initialText);

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData('text/plain');
    if (!mounted || data?.text == null) return;
    setState(() {
      _draft.text = data!.text!;
      _rowCount = _dataRowCount(_draft.text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final rows = _rowCount;
    final submit = rows > _maxCsvRows || _draft.text.trim().isEmpty
        ? null
        : () => Navigator.of(context).pop(_draft.text);
    return CashewBottomSheetShell(
      title: '粘贴 CSV 文本',
      onClose: () => Navigator.of(context).pop(),
      trailing: TextButton(onPressed: submit, child: const Text('预检')),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(onPressed: _paste, child: const Text('从剪贴板粘贴')),
                TextButton(
                  onPressed: () => setState(() {
                    _draft.clear();
                    _rowCount = 0;
                  }),
                  child: const Text('清空'),
                ),
                Text(
                  '已识别 $rows 行 · UTF-8',
                  style: CashewTypography.meta(
                    color: rows > _maxCsvRows ? colors.expense : colors.ink3,
                  ),
                ),
              ],
            ),
            TextField(
              key: const Key('csv_paste_input'),
              controller: _draft,
              onChanged: (v) => setState(() => _rowCount = _dataRowCount(v)),
              minLines: 8,
              maxLines: 12,
              style: CashewTypography.numeric(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: colors.ink,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: colors.surfaceCard,
                hintText: CsvCodecEngine.headers.join(','),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: colors.borderSubtle),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '将导入至「${widget.target}」，提交前先执行服务端预检。单次最多 $_maxCsvRows 行。',
              style: CashewTypography.caption(color: colors.ink3),
            ),
            const SizedBox(height: 12),
            CashewPrimaryButton(
              fullWidth: true,
              borderRadius: 14,
              label: '使用此文本并开始预检',
              onPressed: submit,
            ),
          ],
        ),
      ),
    );
  }
}
