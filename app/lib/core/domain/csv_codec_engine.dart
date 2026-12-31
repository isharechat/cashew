import '../storage/cashew_database.dart';
import 'money_format.dart';

/// Pure Dart RFC-4180 CSV exporter & preflight validator (`docs/design.md` §13).
class CsvPreflightRow {
  const CsvPreflightRow({
    required this.lineNumber,
    required this.type,
    required this.amountCent,
    required this.bizDate,
    this.bizTime,
    required this.accountName,
    this.toAccountName,
    this.ledgerName,
    this.categoryPath,
    this.refundOriginalKey,
    this.savingPlanName,
    this.note,
    required this.effectiveKey,
    this.isDuplicateSkip = false,
  });

  final int lineNumber;
  final String type; // 'expense' | 'income' | 'transfer' | 'refund'
  final int amountCent;
  final String bizDate;
  final String? bizTime;
  final String accountName;
  final String? toAccountName;
  final String? ledgerName;
  final String? categoryPath;
  final String? refundOriginalKey;
  final String? savingPlanName;
  final String? note;
  final String effectiveKey;
  final bool isDuplicateSkip;
}

class CsvPreflightIssue {
  const CsvPreflightIssue({required this.lineNumber, required this.message});

  final int lineNumber;
  final String message;
}

class CsvPreflightResult {
  const CsvPreflightResult({
    required this.validRows,
    required this.skippedDuplicates,
    required this.issues,
  });

  final List<CsvPreflightRow> validRows;
  final int skippedDuplicates;
  final List<CsvPreflightIssue> issues;

  bool get canCommit => issues.isEmpty && validRows.isNotEmpty;
}

abstract final class CsvCodecEngine {
  /// Exact 14-column canonical header matching `docs/contracts/fixtures/csv/01..04`
  /// and `CsvService.EXPECTED_HEADER` on the server (§13).
  static const List<String> headers = [
    'amount',
    'biz_date',
    'biz_time',
    'type',
    'account_name',
    'to_account_name',
    'linked_ledger_name',
    'linked_ledger_id',
    'category_path',
    'refund_original_key',
    'saving_plan_name',
    'note',
    'source',
    'import_source_id',
  ];

  static const String _formulaPrefix = "'";

  /// Reversible category segment escaping per §13: `\` -> `\\`, `/` -> `\/`.
  static String encodeCategoryPath(String rootName, [String? childName]) {
    String esc(String s) => s.replaceAll(r'\', r'\\').replaceAll('/', r'\/');
    if (childName == null || childName.isEmpty) return esc(rootName);
    return '${esc(rootName)}/${esc(childName)}';
  }

  static (String root, String? child) decodeCategoryPath(String raw) {
    final segments = <String>[];
    final buf = StringBuffer();
    var escaped = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (escaped) {
        buf.write(ch);
        escaped = false;
      } else if (ch == r'\') {
        escaped = true;
      } else if (ch == '/') {
        segments.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    if (escaped) buf.write(r'\');
    segments.add(buf.toString());
    if (segments.length >= 2) {
      return (segments[0], segments[1]);
    }
    return (segments[0], null);
  }

  /// Guards against spreadsheet formula injection (`=`, `+`, `-`, `@`, `\t`, `\r`)
  /// symmetrically with server `CsvService.escapeFormula`.
  static String guardFormula(String value) {
    if (value.isEmpty) return value;
    final first = value[0];
    if (first == '=' ||
        first == '+' ||
        first == '-' ||
        first == '@' ||
        first == '\t' ||
        first == '\r') {
      return '$_formulaPrefix$value';
    }
    if (first == _formulaPrefix && value.length > 1) {
      final second = value[1];
      if (second == '=' ||
          second == '+' ||
          second == '-' ||
          second == '@' ||
          second == '\t' ||
          second == '\r' ||
          second == _formulaPrefix) {
        return '$_formulaPrefix$value';
      }
    }
    return value;
  }

  static String unguardFormula(String value) {
    if (value.length >= 2 && value.startsWith(_formulaPrefix)) {
      final second = value[1];
      if (second == '=' ||
          second == '+' ||
          second == '-' ||
          second == '@' ||
          second == '\t' ||
          second == '\r' ||
          second == _formulaPrefix) {
        return value.substring(1);
      }
    }
    return value;
  }

  static String escapeCsvField(String raw) {
    final guarded = guardFormula(raw);
    if (guarded.contains(',') ||
        guarded.contains('"') ||
        guarded.contains('\n') ||
        guarded.contains('\r')) {
      return '"${guarded.replaceAll('"', '""')}"';
    }
    return guarded;
  }

  static String exportTransactionsCsv({
    required List<LocalTransaction> transactions,
    required Map<String, LocalAccount> accountById,
    required Map<String, LocalCategory> categoryById,
    required Map<String, LocalLedger> ledgerById,
    required Map<String, String> savingPlanNameById,
    required String currentUserId,
  }) {
    final txById = {for (final t in transactions) t.id: t};
    final out = StringBuffer();
    out.writeln(headers.join(','));

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      final isOtherMember = tx.accountMasked || tx.createdBy != currentUserId;
      final typeLabel = switch (tx.type) {
        'expense' => '支出',
        'income' => '收入',
        'transfer' => '转账',
        'refund' => '退款',
        _ => tx.type,
      };
      final accName = isOtherMember
          ? ''
          : (tx.accountId != null
                ? (accountById[tx.accountId!]?.name ?? '')
                : '');
      final toAccName = isOtherMember
          ? ''
          : (tx.toAccountId != null
                ? (accountById[tx.toAccountId!]?.name ?? '')
                : '');

      var catPath = '';
      if (tx.type == 'expense' || tx.type == 'income') {
        final cat = tx.categoryId != null ? categoryById[tx.categoryId!] : null;
        if (cat != null) {
          if (cat.parentId != null) {
            final parent = categoryById[cat.parentId!];
            catPath = parent != null
                ? encodeCategoryPath(parent.name, cat.name)
                : encodeCategoryPath(cat.name);
          } else {
            catPath = encodeCategoryPath(cat.name);
          }
        }
      }

      var origKey = '';
      if (tx.type == 'refund' && tx.originalTransactionId != null) {
        final orig = txById[tx.originalTransactionId!];
        origKey = orig?.importSourceId ?? tx.originalTransactionId!;
      }

      final planName = isOtherMember
          ? ''
          : (tx.savingPlanId != null
                ? (savingPlanNameById[tx.savingPlanId!] ?? '')
                : '');
      final effectiveKey = tx.importSourceId ?? tx.id;
      final amountText = CashewMoneyFormat.formatCents(
        tx.amountCent,
        includeCurrencySymbol: false,
        useGrouping: false,
      );

      final linkedLedgerName = tx.scope == 'user' && tx.ledgerId != null
          ? (ledgerById[tx.ledgerId!]?.name ?? '')
          : '';
      final linkedLedgerId = tx.scope == 'user' && tx.ledgerId != null
          ? tx.ledgerId!
          : '';
      final cols = [
        amountText,
        tx.bizDate,
        tx.bizTime ?? '',
        typeLabel,
        escapeCsvField(accName),
        escapeCsvField(toAccName),
        escapeCsvField(linkedLedgerName),
        linkedLedgerId,
        escapeCsvField(catPath),
        escapeCsvField(origKey),
        escapeCsvField(planName),
        escapeCsvField(tx.note ?? ''),
        tx.source,
        escapeCsvField(effectiveKey),
      ];
      out.writeln(cols.join(','));
    }

    return out.toString();
  }

  static CsvPreflightResult preflightCsv({
    required String csvText,
    required Set<String> knownAccountNames,
    required Set<String> knownCategoryPaths,
    required Set<String> existingEffectiveKeys,
  }) {
    final normalized = csvText.startsWith('\uFEFF')
        ? csvText.substring(1)
        : csvText;
    final rows = _parseCsvLines(normalized);
    if (rows.length <= 1) {
      return const CsvPreflightResult(
        validRows: [],
        skippedDuplicates: 0,
        issues: [CsvPreflightIssue(lineNumber: 1, message: 'CSV 文件为空或缺少数据行')],
      );
    }

    if (rows.length - 1 > 5000) {
      return const CsvPreflightResult(
        validRows: [],
        skippedDuplicates: 0,
        issues: [CsvPreflightIssue(lineNumber: 1, message: '单文件最多支持 5000 行')],
      );
    }

    final validRows = <CsvPreflightRow>[];
    final issues = <CsvPreflightIssue>[];
    var skipped = 0;

    for (var i = 1; i < rows.length; i++) {
      final lineNo = i + 1;
      final cols = rows[i];
      if (cols.every((c) => c.trim().isEmpty)) continue;
      if (cols.length < 5) {
        issues.add(CsvPreflightIssue(lineNumber: lineNo, message: '列数不足'));
        continue;
      }

      String col(int idx) =>
          idx < cols.length ? unguardFormula(cols[idx].trim()) : '';

      final amountRaw = col(0);
      final bizDate = col(1);
      final bizTime = col(2);
      final typeRaw = col(3);
      final accName = col(4);
      final toAccName = col(5);
      final ledgerName = col(6);
      final hasLinkedLedgerIdCol = cols.length >= 14;
      final catPath = col(hasLinkedLedgerIdCol ? 8 : 7);
      final refundKey = col(hasLinkedLedgerIdCol ? 9 : 8);
      final planName = col(hasLinkedLedgerIdCol ? 10 : 9);
      final note = col(hasLinkedLedgerIdCol ? 11 : 10);
      final importKeyRaw = col(hasLinkedLedgerIdCol ? 13 : 12);
      final importKey = importKeyRaw.isEmpty
          ? 'csv_line_$lineNo'
          : importKeyRaw;

      final amountCent = _parsePositiveCents(amountRaw);
      if (amountCent == null || amountCent <= 0) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '金额格式无效：$amountRaw'),
        );
        continue;
      }
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(bizDate)) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '业务日期格式无效：$bizDate'),
        );
        continue;
      }

      final type = switch (typeRaw) {
        '支出' || 'expense' => 'expense',
        '收入' || 'income' => 'income',
        '转账' || 'transfer' => 'transfer',
        '退款' || 'refund' => 'refund',
        _ => null,
      };
      if (type == null) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '不支持的账单类型：$typeRaw'),
        );
        continue;
      }

      if (accName.isEmpty) {
        issues.add(
          CsvPreflightIssue(
            lineNumber: lineNo,
            message: '缺少关联账户（含脱敏导出文件禁止盲导回）',
          ),
        );
        continue;
      }
      if (!knownAccountNames.contains(accName)) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '未找到账户：$accName'),
        );
        continue;
      }
      if (type == 'transfer') {
        if (toAccName.isEmpty || !knownAccountNames.contains(toAccName)) {
          issues.add(
            CsvPreflightIssue(
              lineNumber: lineNo,
              message: '转入账户不存在：$toAccName',
            ),
          );
          continue;
        }
      } else if (type == 'expense' || type == 'income') {
        if (catPath.isNotEmpty && !knownCategoryPaths.contains(catPath)) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '未找到分类：$catPath'),
          );
          continue;
        }
      }

      if (existingEffectiveKeys.contains(importKey)) {
        skipped++;
        continue;
      }

      validRows.add(
        CsvPreflightRow(
          lineNumber: lineNo,
          type: type,
          amountCent: amountCent,
          bizDate: bizDate,
          bizTime: bizTime.isEmpty ? null : bizTime,
          accountName: accName,
          toAccountName: toAccName.isEmpty ? null : toAccName,
          ledgerName: ledgerName.isEmpty ? null : ledgerName,
          categoryPath: catPath.isEmpty ? null : catPath,
          refundOriginalKey: refundKey.isEmpty ? null : refundKey,
          savingPlanName: planName.isEmpty ? null : planName,
          note: note.isEmpty ? null : note,
          effectiveKey: importKey,
        ),
      );
    }

    return CsvPreflightResult(
      validRows: validRows,
      skippedDuplicates: skipped,
      issues: issues,
    );
  }

  static int? _parsePositiveCents(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    if (y == null) return null;
    final f = int.parse((m.group(2) ?? '').padRight(2, '0'));
    final total = y * 100 + f;
    if (total <= 0 || total > CashewMoneyFormat.maxSingleAmountCent) {
      return null;
    }
    return total;
  }

  static List<List<String>> _parseCsvLines(String input) {
    final result = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          if (i + 1 < input.length && input[i + 1] == '\n') i++;
          row.add(field.toString());
          field.clear();
          result.add(row);
          row = <String>[];
        } else if (ch == '\n') {
          row.add(field.toString());
          field.clear();
          result.add(row);
          row = <String>[];
        } else {
          field.write(ch);
        }
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      result.add(row);
    }
    return result;
  }
}
