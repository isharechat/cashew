import '../storage/cashew_database.dart';
import 'cashew_clock.dart';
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

  String get _contentSignature => [
    type,
    amountCent.toString(),
    bizDate,
    bizTime ?? '',
    accountName,
    toAccountName ?? '',
    ledgerName ?? '',
    categoryPath ?? '',
    refundOriginalKey ?? '',
    savingPlanName ?? '',
    note ?? '',
  ].join('\u001F');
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
  static final RegExp _bizTimePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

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
        if (ch != r'\' && ch != '/') {
          throw FormatException('分类路径包含非法转义序列：\\$ch');
        }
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
    if (escaped) {
      throw const FormatException('分类路径末尾存在孤立的反斜杠');
    }
    segments.add(buf.toString());
    if (segments.length > 2) {
      throw const FormatException('分类路径最多支持两级（一级/二级）');
    }
    if (segments[0].trim().isEmpty) {
      throw const FormatException('一级分类名称不能为空');
    }
    if (segments.length == 2) {
      if (segments[1].trim().isEmpty) {
        throw const FormatException('二级分类名称不能为空');
      }
      return (segments[0], segments[1]);
    }
    return (segments[0], null);
  }

  static bool _isFormulaTrigger(String ch) =>
      ch == '=' ||
      ch == '+' ||
      ch == '-' ||
      ch == '@' ||
      ch == '\t' ||
      ch == '\r' ||
      ch == '\n';

  static bool _needsFormulaGuard(String value) {
    if (value.isEmpty) return false;
    if (_isFormulaTrigger(value[0])) return true;
    if (value[0] == ' ') {
      for (var i = 1; i < value.length; i++) {
        final ch = value[i];
        if (ch != ' ') return _isFormulaTrigger(ch);
      }
    }
    return false;
  }

  /// Guards against spreadsheet formula injection (`=`, `+`, `-`, `@`, `\t`, `\r`, `\n`,
  /// or leading spaces before a trigger) symmetrically with server `CsvService.escapeFormula`.
  static String guardFormula(String value) {
    if (value.isEmpty) return value;
    if (_needsFormulaGuard(value)) {
      return '$_formulaPrefix$value';
    }
    if (value.startsWith(_formulaPrefix) && value.length > 1) {
      final rest = value.substring(1);
      if (rest.startsWith(_formulaPrefix) || _needsFormulaGuard(rest)) {
        return '$_formulaPrefix$value';
      }
    }
    return value;
  }

  static String unguardFormula(String value) {
    if (value.length >= 2 && value.startsWith(_formulaPrefix)) {
      final rest = value.substring(1);
      if (rest.startsWith(_formulaPrefix) || _needsFormulaGuard(rest)) {
        return rest;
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
      final isOtherCreator = tx.createdBy != currentUserId;
      final typeLabel = switch (tx.type) {
        'expense' => '支出',
        'income' => '收入',
        'transfer' => '转账',
        'refund' => '退款',
        _ => tx.type,
      };
      // Own accounts remain visible even on cross-user inflows/transfers into our account.
      final ownAcc = (!tx.accountMasked && tx.accountId != null)
          ? accountById[tx.accountId!]
          : null;
      final ownToAcc = (!tx.accountMasked && tx.toAccountId != null)
          ? accountById[tx.toAccountId!]
          : null;
      final accName = ownAcc?.name ?? '';
      final toAccName = ownToAcc?.name ?? '';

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

      final planName = (tx.accountMasked || isOtherCreator)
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
    final List<({int lineNumber, List<String> fields})> parsedRows;
    try {
      parsedRows = _parseCsvLinesStrict(normalized);
    } on _CsvSyntaxException catch (e) {
      return CsvPreflightResult(
        validRows: const [],
        skippedDuplicates: 0,
        issues: [
          CsvPreflightIssue(lineNumber: e.lineNumber, message: e.message),
        ],
      );
    }
    if (parsedRows.length <= 1) {
      return const CsvPreflightResult(
        validRows: [],
        skippedDuplicates: 0,
        issues: [CsvPreflightIssue(lineNumber: 1, message: 'CSV 文件为空或缺少数据行')],
      );
    }

    final headerFields = parsedRows.first.fields
        .map((h) => h.trim())
        .toList(growable: false);
    if (headerFields.length != headers.length ||
        !List<int>.generate(
          headers.length,
          (i) => i,
        ).every((i) => headerFields[i] == headers[i])) {
      return const CsvPreflightResult(
        validRows: [],
        skippedDuplicates: 0,
        issues: [CsvPreflightIssue(lineNumber: 1, message: 'CSV 表头与标准 14 列模板不匹配')],
      );
    }

    final nonEmptyDataCount = parsedRows
        .skip(1)
        .where((r) => !r.fields.every((c) => c.trim().isEmpty))
        .length;
    if (nonEmptyDataCount > 5000) {
      return const CsvPreflightResult(
        validRows: [],
        skippedDuplicates: 0,
        issues: [CsvPreflightIssue(lineNumber: 1, message: '单文件最多支持 5000 行')],
      );
    }

    final validRows = <CsvPreflightRow>[];
    final issues = <CsvPreflightIssue>[];
    final seenByKey = <String, CsvPreflightRow>{};
    var skipped = 0;

    for (var i = 1; i < parsedRows.length; i++) {
      final lineNo = parsedRows[i].lineNumber;
      final cols = parsedRows[i].fields;
      if (cols.every((c) => c.trim().isEmpty)) continue;
      if (cols.length != headers.length) {
        issues.add(
          CsvPreflightIssue(
            lineNumber: lineNo,
            message: '列数不匹配（应为 ${headers.length} 列，实际 ${cols.length} 列）',
          ),
        );
        continue;
      }

      String col(int idx) => unguardFormula(cols[idx]).trim();

      final amountRaw = col(0);
      final bizDate = col(1);
      final bizTime = col(2);
      final typeRaw = col(3);
      final accName = col(4);
      final toAccName = col(5);
      final ledgerName = col(6);
      final linkedLedgerId = col(7);
      final catPath = col(8);
      final refundKey = col(9);
      final planName = col(10);
      final note = col(11);
      final importKeyRaw = col(13);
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
      if (!CashewClock.isValidRealIsoDate(bizDate)) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '业务日期无效：$bizDate'),
        );
        continue;
      }
      if (bizTime.isNotEmpty && !_bizTimePattern.hasMatch(bizTime)) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '业务时间格式无效：$bizTime'),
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
      if (type != 'transfer' &&
          (ledgerName.isNotEmpty || linkedLedgerId.isNotEmpty)) {
        issues.add(
          CsvPreflightIssue(lineNumber: lineNo, message: '非转账记录不应填写关联账本列'),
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
        if (toAccName == accName) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '转出账户与转入账户不能相同'),
          );
          continue;
        }
        if (catPath.isNotEmpty || refundKey.isNotEmpty) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '转账记录不应填写分类或退款原单键'),
          );
          continue;
        }
      } else if (type == 'expense' || type == 'income') {
        if (toAccName.isNotEmpty || refundKey.isNotEmpty) {
          issues.add(
            CsvPreflightIssue(
              lineNumber: lineNo,
              message: '收支记录不应填写转入账户或退款原单键',
            ),
          );
          continue;
        }
        if (type == 'expense' && planName.isNotEmpty) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '支出记录不能关联存钱计划'),
          );
          continue;
        }
        if (catPath.isEmpty) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '收支记录缺少分类路径'),
          );
          continue;
        }
        try {
          decodeCategoryPath(catPath);
        } on FormatException catch (e) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: e.message),
          );
          continue;
        }
        if (!knownCategoryPaths.contains(catPath)) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '未找到分类：$catPath'),
          );
          continue;
        }
      } else if (type == 'refund') {
        if (refundKey.isEmpty) {
          issues.add(
            CsvPreflightIssue(lineNumber: lineNo, message: '退款记录缺少关联原支出键'),
          );
          continue;
        }
        if (toAccName.isNotEmpty ||
            catPath.isNotEmpty ||
            planName.isNotEmpty) {
          issues.add(
            CsvPreflightIssue(
              lineNumber: lineNo,
              message: '退款记录不应填写转入账户、分类或存钱计划',
            ),
          );
          continue;
        }
      }

      if (existingEffectiveKeys.contains(importKey)) {
        skipped++;
        continue;
      }

      final row = CsvPreflightRow(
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
      );

      if (importKeyRaw.isNotEmpty) {
        final prev = seenByKey[importKeyRaw];
        if (prev != null) {
          if (prev._contentSignature != row._contentSignature) {
            issues.add(
              CsvPreflightIssue(
                lineNumber: lineNo,
                message: '同一导入键（$importKeyRaw）在文件内存在字段不一致的重复行',
              ),
            );
          } else {
            skipped++;
          }
          continue;
        }
        seenByKey[importKeyRaw] = row;
      }

      validRows.add(row);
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
    final y = BigInt.tryParse(m.group(1)!);
    if (y == null) return null;
    final f = BigInt.from(int.parse((m.group(2) ?? '').padRight(2, '0')));
    final total = y * BigInt.from(100) + f;
    if (total <= BigInt.zero ||
        total > BigInt.from(CashewMoneyFormat.maxSingleAmountCent)) {
      return null;
    }
    return total.toInt();
  }

  static List<({int lineNumber, List<String> fields})> _parseCsvLinesStrict(
    String input,
  ) {
    final result = <({int lineNumber, List<String> fields})>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var justClosedQuote = false;
    var currentLine = 1;
    var rowStartLine = 1;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
            justClosedQuote = true;
          }
        } else {
          if (ch == '\r') {
            if (i + 1 < input.length && input[i + 1] == '\n') {
              field.write('\r\n');
              i++;
            } else {
              field.write(ch);
            }
            currentLine++;
          } else if (ch == '\n') {
            field.write(ch);
            currentLine++;
          } else {
            field.write(ch);
          }
        }
      } else if (justClosedQuote) {
        if (ch == ',') {
          row.add(field.toString());
          field.clear();
          justClosedQuote = false;
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
          row.add(field.toString());
          field.clear();
          justClosedQuote = false;
          result.add((lineNumber: rowStartLine, fields: row));
          row = <String>[];
          currentLine++;
          rowStartLine = currentLine;
        } else {
          throw _CsvSyntaxException(currentLine, '引号闭合后存在非法字符');
        }
      } else {
        if (ch == '"') {
          if (field.isNotEmpty) {
            throw _CsvSyntaxException(currentLine, '未加引号字段中出现非法引号');
          }
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString());
          field.clear();
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
          row.add(field.toString());
          field.clear();
          result.add((lineNumber: rowStartLine, fields: row));
          row = <String>[];
          currentLine++;
          rowStartLine = currentLine;
        } else {
          field.write(ch);
        }
      }
    }
    if (inQuotes) {
      throw _CsvSyntaxException(rowStartLine, '存在未闭合的引号字段');
    }
    if (field.isNotEmpty || row.isNotEmpty || justClosedQuote) {
      row.add(field.toString());
      result.add((lineNumber: rowStartLine, fields: row));
    }
    return result;
  }
}

class _CsvSyntaxException implements Exception {
  const _CsvSyntaxException(this.lineNumber, this.message);

  final int lineNumber;
  final String message;
}
