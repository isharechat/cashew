#!/usr/bin/env python3
"""
Cashew (金小满) v1.0 Contract & Fixture Verification Suite.

Zero external pip/npm dependencies: uses Python 3 standard library + Ruby Psych
(or PyYAML if installed) for strict YAML 1.2 parsing of OpenAPI 3.1.

Run:
    python3 docs/contracts/verify_contracts.py -v
"""

import calendar
import csv
import datetime
import io
import json
import os
import re
import subprocess
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

CONTRACTS_DIR = Path(__file__).resolve().parent
OPENAPI_PATH = CONTRACTS_DIR / "openapi.yaml"

SNAKE_CASE_RE = re.compile(r"^[a-z][a-z0-9]*(_[a-z0-9]+)*$")


def load_yaml(path: Path) -> Dict[str, Any]:
    """Load YAML file strictly via PyYAML (if installed) or macOS Ruby Psych."""
    if not path.exists():
        raise FileNotFoundError(f"YAML file not found: {path}")
    try:
        import yaml  # type: ignore

        with path.open("r", encoding="utf-8") as fh:
            data = yaml.safe_load(fh)
        if not isinstance(data, dict):
            raise ValueError(f"Expected mapping at root of {path}")
        return data
    except ImportError:
        pass

    ruby_code = (
        "require 'yaml'; require 'json'; "
        "data = YAML.safe_load(File.read(ARGV[0]), permitted_classes: [], aliases: true); "
        "STDOUT.write(JSON.generate(data))"
    )
    proc = subprocess.run(
        ["ruby", "-e", ruby_code, str(path)],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise ValueError(f"YAML parse error in {path}:\n{proc.stderr}")
    data = json.loads(proc.stdout)
    if not isinstance(data, dict):
        raise ValueError(f"Expected mapping at root of {path}")
    return data


def resolve_ref(root: Dict[str, Any], ref: str) -> Any:
    """Resolve an internal JSON Pointer ref like '#/components/schemas/Foo'."""
    if not ref.startswith("#/"):
        raise ValueError(f"External or invalid $ref not permitted: {ref}")
    cur: Any = root
    for part in ref[2:].split("/"):
        key = part.replace("~1", "/").replace("~0", "~")
        if not isinstance(cur, dict) or key not in cur:
            raise KeyError(f"Unresolved $ref pointer: {ref} (missing '{key}')")
        cur = cur[key]
    return cur


def collect_refs(obj: Any, refs: Set[str]) -> None:
    """Recursively gather all $ref strings in a parsed OpenAPI document."""
    if isinstance(obj, dict):
        if "$ref" in obj and isinstance(obj["$ref"], str):
            refs.add(obj["$ref"])
        for val in obj.values():
            collect_refs(val, refs)
    elif isinstance(obj, list):
        for item in obj:
            collect_refs(item, refs)


def collect_schema_property_names(
    obj: Any, path_prefix: str, bad_names: List[Tuple[str, str]]
) -> None:
    """Ensure every schema property name across components & inline schemas is snake_case."""
    if isinstance(obj, dict):
        props = obj.get("properties")
        if isinstance(props, dict):
            for prop_name, prop_schema in props.items():
                if not SNAKE_CASE_RE.match(prop_name):
                    bad_names.append((f"{path_prefix}.properties", prop_name))
                collect_schema_property_names(
                    prop_schema, f"{path_prefix}.properties.{prop_name}", bad_names
                )
        for key, val in obj.items():
            if key == "properties":
                continue
            collect_schema_property_names(val, f"{path_prefix}.{key}", bad_names)
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            collect_schema_property_names(item, f"{path_prefix}[{idx}]", bad_names)


class TestOpenApiContract(unittest.TestCase):
    """Slice 1: Structural, semantic, and domain invariants of docs/contracts/openapi.yaml."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.spec = load_yaml(OPENAPI_PATH)

    def test_openapi_31_version_and_metadata(self) -> None:
        self.assertEqual(self.spec.get("openapi"), "3.1.0")
        info = self.spec.get("info", {})
        self.assertIn("Cashew", info.get("title", ""))
        self.assertEqual(info.get("version"), "1.0.0")
        servers = self.spec.get("servers", [])
        self.assertTrue(len(servers) >= 1)

    def test_all_refs_resolve_with_zero_dangling_pointers(self) -> None:
        refs: Set[str] = set()
        collect_refs(self.spec, refs)
        self.assertGreater(len(refs), 30, "Expected rich component schema reuse via $ref")
        for ref in sorted(refs):
            resolved = resolve_ref(self.spec, ref)
            self.assertIsNotNone(resolved, f"$ref resolved to None: {ref}")

    def test_all_schema_properties_are_strict_snake_case(self) -> None:
        bad: List[Tuple[str, str]] = []
        collect_schema_property_names(self.spec.get("components", {}), "components", bad)
        collect_schema_property_names(self.spec.get("paths", {}), "paths", bad)
        self.assertEqual(bad, [], f"Non-snake_case property names found: {bad}")

    def test_core_scalar_primitives_and_boundaries(self) -> None:
        schemas = self.spec["components"]["schemas"]

        # Integer cents capped at 99,999,999,999 (¥999,999,999.99)
        pos_cent = schemas["PositiveAmountCent"]
        self.assertEqual(pos_cent["type"], "integer")
        self.assertEqual(pos_cent["minimum"], 1)
        self.assertEqual(pos_cent["maximum"], 99_999_999_999)

        signed_cent = schemas["SignedSingleAmountCent"]
        self.assertEqual(signed_cent["type"], "integer")
        self.assertEqual(signed_cent["minimum"], -99_999_999_999)
        self.assertEqual(signed_cent["maximum"], 99_999_999_999)

        # 64-bit sequence/version/epoch string transport (IEEE-754 safe)
        u64 = schemas["Uint64String"]
        self.assertEqual(u64["type"], "string")
        u64_re = re.compile(u64["pattern"])
        self.assertTrue(u64_re.match("0"))
        self.assertTrue(u64_re.match("1"))
        self.assertTrue(u64_re.match("9223372036854775807"))
        self.assertFalse(u64_re.match("01"))
        self.assertFalse(u64_re.match("-1"))

        s64 = schemas["SignedInt64String"]
        self.assertEqual(s64["type"], "string")
        s64_re = re.compile(s64["pattern"])
        self.assertTrue(s64_re.match("0"))
        self.assertTrue(s64_re.match("-9223372036854775808"))
        self.assertTrue(s64_re.match("9223372036854775807"))
        self.assertFalse(s64_re.match("-0"))
        self.assertFalse(s64_re.match("+10"))

        # BizDate YYYY-MM-DD and BizTime HH:mm and IsoTimestamp
        date_re = re.compile(schemas["BizDate"]["pattern"])
        self.assertTrue(date_re.match("2026-02-28"))
        self.assertFalse(date_re.match("2026/02/28"))

        time_re = re.compile(schemas["BizTime"]["pattern"])
        self.assertTrue(time_re.match("00:00"))
        self.assertTrue(time_re.match("23:59"))
        self.assertFalse(time_re.match("24:00"))
        self.assertFalse(time_re.match("09:00:00"))

        ts_re = re.compile(schemas["IsoTimestamp"]["pattern"])
        self.assertTrue(ts_re.match("2026-03-01T09:00:00+08:00"))
        self.assertTrue(ts_re.match("2026-03-01T01:00:00.123Z"))
        self.assertFalse(ts_re.match("2026-03-01T09:00:00"))

    def test_error_response_and_retryable_contract(self) -> None:
        schemas = self.spec["components"]["schemas"]
        err = schemas["ErrorResponse"]
        for req_field in ("error_code", "message", "retryable", "request_id", "timestamp"):
            self.assertIn(req_field, err["required"])
        err_codes = set(schemas["ErrorCode"]["enum"])
        required_codes = {
            "AUTH_INVALID_CREDENTIALS",
            "AUTH_TOKEN_EXPIRED",
            "AUTH_EPOCH_MISMATCH",
            "AUTH_REFRESH_REVOKED",
            "AUTH_REGISTRATION_CLOSED",
            "AUTH_INVITE_INVALID",
            "AUTH_FORBIDDEN",
            "PROTOCOL_VERSION_UNSUPPORTED",
            "INSTANCE_ID_MISMATCH",
            "SYNC_EPOCH_MISMATCH",
            "MEMBERSHIP_EPOCH_MISMATCH",
            "CONTENT_EPOCH_MISMATCH",
            "LEDGER_VERSION_MISMATCH",
            "BASE_SEQ_CONFLICT",
            "TOMBSTONE_CONFLICT",
            "IDEMPOTENCY_PAYLOAD_MISMATCH",
            "SNAPSHOT_EXPIRED",
            "SYNC_ROUND_INCONSISTENT",
            "LOCK_TIMEOUT",
            "VALIDATION_FAILED",
            "AMOUNT_OUT_OF_RANGE",
            "OPENING_EFFECTIVE_DATE_VIOLATION",
            "ENTITY_REFERENCED_ARCHIVE_ONLY",
            "ACCOUNT_ARCHIVED",
            "CATEGORY_ARCHIVED",
            "CATEGORY_NAME_CONFLICT",
            "CATEGORY_DEPTH_EXCEEDED",
            "REFUND_AMOUNT_EXCEEDS_ORIGINAL",
            "REFUND_ORIGINAL_HAS_ACTIVE_REFUNDS",
            "REFUND_ORIGINAL_INVALID",
            "REFUND_DATE_BEFORE_ORIGINAL",
            "TRANSACTION_TYPE_IMMUTABLE",
            "TRANSACTION_FROZEN_READ_ONLY",
            "ACCOUNT_BALANCE_VERSION_MISMATCH",
            "ADJUSTMENT_ZERO_DELTA",
            "ADJUSTMENT_IMMUTABLE",
            "INVALID_OPENING_BILLED_DEBT",
            "SAVING_PLAN_NAME_CONFLICT",
            "SAVING_PLAN_INACTIVE",
            "SAVING_PLAN_BINDING_MISMATCH",
            "SAVING_PLAN_EXISTING_DEPOSIT_MISMATCH",
            "LAST_OWNER_PROTECTED",
            "SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS",
            "LEDGER_MIGRATE_SAME_LEDGER",
            "CSV_ROW_LIMIT_EXCEEDED",
            "CSV_DUPLICATE_KEY_FIELD_MISMATCH",
            "CSV_MISSING_REFERENCE",
            "CSV_AMBIGUOUS_LEDGER_NAME",
            "CSV_SHARED_MASKED_EXPORT_NOT_IMPORTABLE",
            "CSV_CATEGORY_PATH_INVALID",
            "CSV_OPENING_EFFECTIVE_DATE_CONFLICT",
        }
        missing = required_codes - err_codes
        self.assertEqual(missing, set(), f"Missing required ErrorCode values: {missing}")

    def test_required_endpoints_and_unique_operation_ids(self) -> None:
        paths = self.spec["paths"]
        required_endpoints = [
            # Meta & Auth & Admin
            ("get", "/api/v1/meta"),
            ("post", "/api/v1/auth/register"),
            ("post", "/api/v1/auth/login"),
            ("post", "/api/v1/auth/refresh"),
            ("post", "/api/v1/auth/logout"),
            ("get", "/api/v1/auth/me"),
            ("post", "/api/v1/auth/change-password"),
            ("get", "/api/v1/admin/registration-invites"),
            ("post", "/api/v1/admin/registration-invites"),
            ("post", "/api/v1/admin/registration-invites/{invite_id}/revoke"),
            # Dual-domain sync
            ("post", "/api/v1/sync/handshake"),
            ("post", "/api/v1/sync/push"),
            ("post", "/api/v1/sync/rounds"),
            ("post", "/api/v1/sync/pull/user"),
            ("post", "/api/v1/sync/pull/ledger"),
            # 5 Online command classes
            ("get", "/api/v1/ledgers"),
            ("post", "/api/v1/ledgers"),
            ("post", "/api/v1/ledgers/join"),
            ("patch", "/api/v1/ledgers/{ledger_id}"),
            ("post", "/api/v1/ledgers/{ledger_id}/hide"),
            ("get", "/api/v1/ledgers/{ledger_id}/members"),
            ("get", "/api/v1/ledgers/{ledger_id}/invites"),
            ("post", "/api/v1/ledgers/{ledger_id}/invites"),
            ("post", "/api/v1/ledgers/{ledger_id}/invites/{invite_id}/revoke"),
            ("post", "/api/v1/ledgers/{ledger_id}/members/{target_user_id}/remove"),
            ("post", "/api/v1/ledgers/{ledger_id}/leave"),
            ("post", "/api/v1/ledgers/{ledger_id}/transfer-ownership"),
            ("post", "/api/v1/ledgers/{ledger_id}/clear-transactions/preview"),
            ("post", "/api/v1/ledgers/{ledger_id}/clear-transactions"),
            ("post", "/api/v1/ledgers/{ledger_id}/delete/preview"),
            ("post", "/api/v1/ledgers/{ledger_id}/delete"),
            ("post", "/api/v1/ledgers/{ledger_id}/migrate/preview"),
            ("post", "/api/v1/ledgers/{ledger_id}/migrate"),
            # Accounts, credit card split, reconciliation
            ("get", "/api/v1/accounts"),
            ("post", "/api/v1/accounts"),
            ("patch", "/api/v1/accounts/{account_id}"),
            ("post", "/api/v1/accounts/{account_id}/archive"),
            ("post", "/api/v1/accounts/{account_id}/unarchive"),
            ("delete", "/api/v1/accounts/{account_id}"),
            ("post", "/api/v1/accounts/{account_id}/credit-card-split"),
            ("get", "/api/v1/accounts/{account_id}/adjustments"),
            ("post", "/api/v1/accounts/{account_id}/adjustments"),
            ("delete", "/api/v1/accounts/{account_id}/adjustments/{adjustment_id}"),
            # Categories & Transactions
            ("get", "/api/v1/ledgers/{ledger_id}/categories"),
            ("post", "/api/v1/ledgers/{ledger_id}/categories"),
            ("patch", "/api/v1/ledgers/{ledger_id}/categories/{category_id}"),
            ("post", "/api/v1/ledgers/{ledger_id}/categories/{category_id}/archive"),
            ("delete", "/api/v1/ledgers/{ledger_id}/categories/{category_id}"),
            ("get", "/api/v1/ledgers/{ledger_id}/transactions"),
            ("post", "/api/v1/transactions"),
            ("patch", "/api/v1/transactions/{transaction_id}"),
            ("delete", "/api/v1/transactions/{transaction_id}"),
            # Saving plans & Recurring tasks
            ("get", "/api/v1/saving-plans"),
            ("post", "/api/v1/saving-plans"),
            ("patch", "/api/v1/saving-plans/{saving_plan_id}"),
            ("post", "/api/v1/saving-plans/{saving_plan_id}/archive"),
            ("delete", "/api/v1/saving-plans/{saving_plan_id}"),
            ("get", "/api/v1/recurring-tasks"),
            ("post", "/api/v1/recurring-tasks"),
            ("patch", "/api/v1/recurring-tasks/{recurring_task_id}"),
            ("post", "/api/v1/recurring-tasks/{recurring_task_id}/pause"),
            ("post", "/api/v1/recurring-tasks/{recurring_task_id}/resume"),
            ("delete", "/api/v1/recurring-tasks/{recurring_task_id}"),
            # CSV precheck / import / export
            ("post", "/api/v1/ledgers/{ledger_id}/csv/precheck"),
            ("post", "/api/v1/ledgers/{ledger_id}/csv/import"),
            ("get", "/api/v1/ledgers/{ledger_id}/csv/export"),
            ("post", "/api/v1/personal/transfers/csv/precheck"),
            ("post", "/api/v1/personal/transfers/csv/import"),
            ("get", "/api/v1/personal/transfers/csv/export"),
        ]
        for method, path in required_endpoints:
            self.assertIn(path, paths, f"Missing endpoint path: {path}")
            self.assertIn(method, paths[path], f"Missing method {method.upper()} on {path}")

        # Verify unique operationIds across all operations and public vs bearer security
        op_ids: Set[str] = set()
        public_ops = {
            ("get", "/api/v1/meta"),
            ("post", "/api/v1/auth/register"),
            ("post", "/api/v1/auth/login"),
            ("post", "/api/v1/auth/refresh"),
        }
        for path, item in paths.items():
            for method in ("get", "post", "put", "patch", "delete"):
                if method not in item:
                    continue
                op = item[method]
                op_id = op.get("operationId")
                self.assertTrue(op_id, f"Missing operationId on {method.upper()} {path}")
                self.assertNotIn(op_id, op_ids, f"Duplicate operationId: {op_id}")
                op_ids.add(op_id)
                if (method, path) in public_ops:
                    self.assertEqual(
                        op.get("security"),
                        [],
                        f"Public op {method.upper()} {path} must declare security: []",
                    )

    def test_meta_response_required_fields(self) -> None:
        meta_schema = self.spec["components"]["schemas"]["MetaResponse"]
        for field in (
            "instance_id",
            "protocol_version",
            "minimum_client_version",
            "sync_epoch",
            "health",
            "timezone",
            "currency",
            "open_registration",
        ):
            self.assertIn(field, meta_schema["required"])

    def test_no_out_of_scope_v1_features(self) -> None:
        raw = OPENAPI_PATH.read_text(encoding="utf-8").lower()
        forbidden_tokens = [
            "/installment",
            "/budget",
            "/reimbursement",
            "/attachments",
            "/recurring-tasks/trigger",
            "/cron/run",
            "exchange_rate",
            "debt_iou",
        ]
        for tok in forbidden_tokens:
            self.assertNotIn(tok, raw, f"Out-of-scope v1 token found in openapi.yaml: {tok}")

    def test_all_64bit_counters_use_uint64_string_schema(self) -> None:
        """Every monotonic seq/version/epoch field must use Uint64String (except protocol/client version strings)."""
        ignored = {"protocol_version", "client_protocol_version", "minimum_client_version", "client_version"}
        violations: List[str] = []

        def walk(obj: Any, ctx: str) -> None:
            if isinstance(obj, dict):
                props = obj.get("properties")
                if isinstance(props, dict):
                    for name, prop in props.items():
                        if name in ignored:
                            continue
                        if (
                            name.endswith("_seq")
                            or name.endswith("_version")
                            or name.endswith("_epoch")
                            or name in ("high_watermark", "latest_seq", "since_seq", "seq")
                        ):
                            ref = prop.get("$ref")
                            one_of_refs = [
                                item.get("$ref")
                                for item in prop.get("oneOf", [])
                                if isinstance(item, dict) and "$ref" in item
                            ]
                            if ref != "#/components/schemas/Uint64String" and "#/components/schemas/Uint64String" not in one_of_refs:
                                violations.append(f"{ctx}.{name} -> {prop}")
                        walk(prop, f"{ctx}.{name}")
                for k, v in obj.items():
                    if k != "properties":
                        walk(v, f"{ctx}.{k}")
            elif isinstance(obj, list):
                for i, item in enumerate(obj):
                    walk(item, f"{ctx}[{i}]")

        walk(self.spec["components"]["schemas"], "schemas")
        self.assertEqual(violations, [], f"64-bit counters not using Uint64String: {violations}")


class TestDualDomainAndSyncDocs(unittest.TestCase):
    """Slice 2: Dual-domain constraint table & sync state machine contract completeness."""

    def test_dual_domain_constraints_document_complete(self) -> None:
        path = CONTRACTS_DIR / "dual-domain-constraints.md"
        self.assertTrue(path.exists(), f"Missing {path}")
        text = path.read_text(encoding="utf-8")
        required_markers = [
            # Four forms + masked projection
            "形态 ①",
            "形态 ②",
            "形态 ③",
            "形态 ④",
            "account_masked",
            "author_detached",
            # Unique constraints
            "UNIQUE NULLS NOT DISTINCT",
            "origin_ledger_id",
            "origin_transaction_id",
            "recurring_occurrence_log",
            "planned_occurrence",
            "import_source_id",
            "effective_key",
            # Unified lock order
            "account_id",
            "user_seq_counter",
            "ledger_seq_counter",
            "lock_timeout",
            # Permission matrix
            "member",
            "owner",
            # 5 online command classes
            "创建账本",
            "邀请码加入账本",
            "普通账本管理",
            "清除账单",
            "迁移账本",
            "expected_ledger_version",
            "content_epoch",
            "membership_epoch",
        ]
        for marker in required_markers:
            self.assertIn(marker, text, f"dual-domain-constraints.md missing required marker: {marker}")

    def test_sync_state_machine_document_complete(self) -> None:
        path = CONTRACTS_DIR / "sync-state-machine.md"
        self.assertTrue(path.exists(), f"Missing {path}")
        text = path.read_text(encoding="utf-8")
        required_markers = [
            "instance_id",
            "auth_epoch",
            "sync_epoch",
            "membership_epoch",
            "content_epoch",
            "depends_on",
            "sync_round_id",
            "snapshot_id",
            "expires_at",
            "account_balance_version",
            "base_seq",
            "mutation_id",
            "TOMBSTONE_CONFLICT",
            "ACCOUNT_BALANCE_VERSION_MISMATCH",
            "3 轮",
            "500",
            "100",
            "refresh_token",
        ]
        for marker in required_markers:
            self.assertIn(marker, text, f"sync-state-machine.md missing required marker: {marker}")


def parse_biz_date(s: str) -> datetime.date:
    return datetime.date.fromisoformat(s)


def replay_credit_card_cycle(
    statement_balance_cent: int,
    statement_due_cent: int,
    post_events: List[Dict[str, Any]],
) -> Dict[str, int]:
    """Independent reference implementation of docs/design.md §8.1 sequential event replay."""
    def event_sort_key(ev: Dict[str, Any]) -> Tuple[str, str, str, str]:
        eff_date = ev["effective_date"]
        if ev["kind"] == "adjustment":
            # created_at in Asia/Shanghai (+08:00)
            created_dt = datetime.datetime.fromisoformat(ev["created_at"])
            shanghai_dt = created_dt.astimezone(datetime.timezone(datetime.timedelta(hours=8)))
            if shanghai_dt.date().isoformat() == eff_date:
                ev_time = shanghai_dt.strftime("%H:%M:%S")
            else:
                ev_time = "23:59:59"
        else:
            bt = ev.get("biz_time")
            ev_time = f"{bt}:00" if bt else "00:00:00"
        return (eff_date, ev_time, ev["created_at"], ev["id"])

    running_balance = statement_balance_cent
    rem = statement_due_cent
    cash_repaid = 0
    income_offset = 0
    adj_reduced = 0

    for ev in sorted(post_events, key=event_sort_key):
        kind = ev["kind"]
        if kind == "spend":
            running_balance -= ev["amount_cent"]
        elif kind in ("repayment", "refund_to_card"):
            x = ev["amount_cent"]
            running_balance += x
            debt_after = max(0, -running_balance)
            d = min(rem, x)
            rem -= d
            cash_repaid += d
            if rem > debt_after:
                adj_reduced += rem - debt_after
                rem = debt_after
        elif kind == "direct_income":
            x = ev["amount_cent"]
            running_balance += x
            debt_after = max(0, -running_balance)
            if rem > debt_after:
                income_offset += rem - debt_after
                rem = debt_after
        elif kind == "adjustment":
            delta = ev["delta_cent"]
            running_balance += delta
            debt_after = max(0, -running_balance)
            if delta > 0 and rem > debt_after:
                adj_reduced += rem - debt_after
                rem = debt_after
        else:
            raise ValueError(f"Unknown credit card event kind: {kind}")

        debt_after = max(0, -running_balance)
        assert 0 <= rem <= debt_after, f"Invariant broken: rem={rem}, debt_after={debt_after}"
        assert statement_due_cent == cash_repaid + income_offset + adj_reduced + rem

    return {
        "running_balance_cent": running_balance,
        "total_debt_cent": max(0, -running_balance),
        "statement_due_cent": statement_due_cent,
        "cash_repaid_cent": cash_repaid,
        "income_offset_cent": income_offset,
        "adj_reduced_cent": adj_reduced,
        "remaining_due_cent": rem,
    }


def clamp_day(year: int, month: int, day: int) -> datetime.date:
    last_day = calendar.monthrange(year, month)[1]
    return datetime.date(year, month, min(day, last_day))


def compute_due_date_for_statement(
    stmt_date: datetime.date, rule: Dict[str, Any]
) -> datetime.date:
    if rule["rule_type"] == "days_after_statement":
        return stmt_date + datetime.timedelta(days=rule["value"])
    if rule["rule_type"] == "fixed_day":
        day = rule["value"]
        cand = clamp_day(stmt_date.year, stmt_date.month, day)
        if cand > stmt_date:
            return cand
        nxt_y = stmt_date.year + (1 if stmt_date.month == 12 else 0)
        nxt_m = 1 if stmt_date.month == 12 else stmt_date.month + 1
        return clamp_day(nxt_y, nxt_m, day)
    raise ValueError(f"Unknown due_day_rule: {rule}")


def compute_interest_free_days(
    purchase_date: datetime.date,
    statement_day: int,
    due_day_rule: Dict[str, Any],
    inclusion: str,
) -> int:
    # Determine which statement date captures purchase_date
    cur_stmt = clamp_day(purchase_date.year, purchase_date.month, statement_day)
    if purchase_date < cur_stmt or (purchase_date == cur_stmt and inclusion == "previous_cycle"):
        target_stmt = cur_stmt
    else:
        nxt_y = purchase_date.year + (1 if purchase_date.month == 12 else 0)
        nxt_m = 1 if purchase_date.month == 12 else purchase_date.month + 1
        target_stmt = clamp_day(nxt_y, nxt_m, statement_day)
    due = compute_due_date_for_statement(target_stmt, due_day_rule)
    return (due - purchase_date).days


class TestFinancialTruthFixtures(unittest.TestCase):
    """Slice 3: Independent arithmetic & invariant verification of all financial truth fixtures."""

    @classmethod
    def setUpClass(cls) -> None:
        path = CONTRACTS_DIR / "fixtures" / "financial-truth-fixtures.json"
        if not path.exists():
            raise FileNotFoundError(f"Missing financial truth fixtures: {path}")
        cls.data = json.loads(path.read_text(encoding="utf-8"))
        cls.cases = cls.data["cases"]

    def test_cross_ledger_same_card_and_net_worth(self) -> None:
        c = self.cases["cross_ledger_same_card_balance"]
        as_of = parse_biz_date(c["as_of_date"])
        bal = {a["id"]: a["opening_balance_cent"] for a in c["accounts"]}
        eff = {a["id"]: parse_biz_date(a["opening_effective_date"]) for a in c["accounts"] if a.get("opening_effective_date")}

        for tx in c["transactions"]:
            tx_date = parse_biz_date(tx["biz_date"])
            if tx_date > as_of:
                continue
            acc = tx["account_id"]
            if acc in eff and tx_date < eff[acc]:
                continue
            if tx["type"] == "expense":
                bal[acc] -= tx["amount_cent"]
            elif tx["type"] in ("income", "refund"):
                bal[acc] += tx["amount_cent"]
            elif tx["type"] == "transfer":
                bal[acc] -= tx["amount_cent"]
                bal[tx["to_account_id"]] += tx["amount_cent"]

        exp = c["expected"]
        self.assertEqual(bal, exp["account_balances_today_cent"])
        total_assets = sum(
            bal[a["id"]] for a in c["accounts"] if a["include_in_net_worth"] and bal[a["id"]] > 0
        )
        total_liabilities = sum(
            bal[a["id"]] for a in c["accounts"] if a["include_in_net_worth"] and bal[a["id"]] < 0
        )
        net_worth = total_assets + total_liabilities
        self.assertEqual(total_assets, exp["total_assets_cent"])
        self.assertEqual(total_liabilities, exp["total_liabilities_cent"])
        self.assertEqual(net_worth, exp["net_worth_cent"])
        self.assertEqual(exp["net_worth_cent"], 659000)

        # Ledger daily monthly report includes future biz_date tx and excludes transfer
        daily_txs = [
            tx for tx in c["transactions"]
            if tx.get("scope") == "ledger" and tx.get("ledger_id") == "ledger_daily"
        ]
        daily_inc = sum(tx["amount_cent"] for tx in daily_txs if tx["type"] == "income")
        daily_exp = sum(tx["amount_cent"] for tx in daily_txs if tx["type"] == "expense")
        self.assertEqual(daily_inc, exp["ledger_daily_month_report"]["income_cent"])
        self.assertEqual(daily_exp, exp["ledger_daily_month_report"]["expense_cent"])
        self.assertEqual(daily_inc - daily_exp, exp["ledger_daily_month_report"]["balance_cent"])

    def test_opening_balance_and_effective_date(self) -> None:
        c = self.cases["opening_balance_and_effective_date"]
        self.assertIsNone(c["zero_balance_account"]["opening_effective_date"])
        self.assertTrue(c["zero_balance_account"]["allow_early_backfill"])
        self.assertEqual(
            c["nonzero_offline_account"]["opening_effective_date"],
            c["nonzero_offline_account"]["client_created_biz_date"],
        )
        self.assertNotEqual(
            c["nonzero_offline_account"]["opening_effective_date"],
            c["nonzero_offline_account"]["uploaded_biz_date"],
        )
        shift = c["guided_backfill_shift"]
        self.assertEqual(
            shift["new_opening_balance_cent"] - shift["backfill_expense_cent"],
            shift["expected_balance_after_shift_cent"],
        )
        self.assertEqual(
            shift["expected_balance_after_shift_cent"],
            shift["original_opening_balance_cent"],
        )

    def test_refund_protection_and_reclassification(self) -> None:
        c = self.cases["refund_protection_and_reclassification"]
        orig = c["original_expense"]
        r1, r2 = c["refunds"]
        self.assertEqual(orig["amount_cent"] - r1["amount_cent"], c["expected"]["feb_dining_net_expense_cent"])
        self.assertEqual(-r2["amount_cent"], c["expected"]["mar_dining_net_expense_cent"])
        self.assertEqual(r1["amount_cent"] + r2["amount_cent"], orig["amount_cent"])
        self.assertEqual(c["expected"]["after_delete_refund2_headroom_cent"], r2["amount_cent"])
        self.assertEqual(c["expected"]["mar_only_negative_donut_empty"], True)
        self.assertFalse(c["expected"]["refund1_offsets_credit_card_statement"])

    def test_credit_card_opening_split_and_reinstall(self) -> None:
        c = self.cases["credit_card_opening_split_and_reinstall"]
        total_debt = -c["opening_balance_cent"]
        self.assertEqual(total_debt, 100000)
        self.assertEqual(c["pending_split_expected"]["statement_due_status"], "insufficient_data")

        for split_case in c["valid_splits"]:
            billed = split_case["opening_billed_debt_cent"]
            unbilled = total_debt - billed
            self.assertTrue(0 <= billed <= total_debt)
            self.assertEqual(split_case["reinstalled_statement_due_cent"], billed)
            self.assertEqual(split_case["expected_unbilled_opening_debt_cent"], unbilled)

        for bad_split in c["invalid_splits"]:
            billed = bad_split["opening_billed_debt_cent"]
            self.assertFalse(0 <= billed <= total_debt)
            self.assertEqual(bad_split["expected_error_code"], "INVALID_OPENING_BILLED_DEBT")

        # Next natural cycle graduation check
        grad = c["next_cycle_graduation"]
        next_bal = c["opening_balance_cent"] - grad["cycle_spend_cent"] + grad["cycle_repay_cent"]
        self.assertEqual(max(0, -next_bal), grad["expected_next_statement_due_cent"])

    def test_credit_card_statement_100_baseline(self) -> None:
        c = self.cases["credit_card_statement_100_baseline"]
        res = replay_credit_card_cycle(
            c["statement_balance_cent"], c["statement_due_cent"], c["post_statement_events"]
        )
        for k, v in c["expected"].items():
            if k in res:
                self.assertEqual(res[k], v, f"Mismatch on {k}")
        self.assertEqual(res["total_debt_cent"], 8000)
        self.assertEqual(res["cash_repaid_cent"], 5000)
        self.assertEqual(res["remaining_due_cent"], 5000)

        # Backfill pre-statement spend 2000
        bf = c["with_pre_statement_backfill"]
        res_bf = replay_credit_card_cycle(
            c["statement_balance_cent"] - bf["backfill_spend_cent"],
            c["statement_due_cent"] + bf["backfill_spend_cent"],
            c["post_statement_events"],
        )
        self.assertEqual(res_bf["statement_due_cent"], 12000)
        self.assertEqual(res_bf["cash_repaid_cent"], 5000)
        self.assertEqual(res_bf["remaining_due_cent"], 7000)
        self.assertEqual(res_bf["total_debt_cent"], 10000)
        for k, v in bf["expected"].items():
            if k in res_bf:
                self.assertEqual(res_bf[k], v, f"Backfill mismatch on {k}")

    def test_credit_card_same_day_zero_adjust_then_spend(self) -> None:
        c = self.cases["credit_card_same_day_zero_adjust_then_spend"]
        sub_a = c["same_day_0900_adjust_then_1200_spend"]
        res_a = replay_credit_card_cycle(
            sub_a["statement_balance_cent"], sub_a["statement_due_cent"], sub_a["post_statement_events"]
        )
        self.assertEqual(res_a["total_debt_cent"], 3000)
        self.assertEqual(res_a["remaining_due_cent"], 0)
        self.assertEqual(res_a["cash_repaid_cent"], 0)
        self.assertEqual(res_a["adj_reduced_cent"], 10000)
        self.assertEqual(res_a["income_offset_cent"], 0)
        for k, v in sub_a["expected"].items():
            if k in res_a:
                self.assertEqual(res_a[k], v)
        self.assertFalse(sub_a["expected"]["is_overdue"])

        # Subcase B: historical date adjustment replays at 23:59:59 after 18:00 spend
        sub_b = c["historical_date_end_of_day_adjust"]
        res_b = replay_credit_card_cycle(
            sub_b["statement_balance_cent"], sub_b["statement_due_cent"], sub_b["post_statement_events"]
        )
        self.assertEqual(res_b["total_debt_cent"], 5000)
        self.assertEqual(res_b["remaining_due_cent"], 5000)
        self.assertEqual(res_b["adj_reduced_cent"], 5000)
        for k, v in sub_b["expected"].items():
            if k in res_b:
                self.assertEqual(res_b[k], v)

        # Subcase C: post-statement debt-increasing adjustment (+20 debt => delta -2000)
        sub_c = c["post_statement_increase_debt_20"]
        res_c = replay_credit_card_cycle(
            sub_c["statement_balance_cent"], sub_c["statement_due_cent"], sub_c["post_statement_events"]
        )
        self.assertEqual(res_c["statement_due_cent"], 10000)
        self.assertEqual(res_c["remaining_due_cent"], 10000)
        self.assertEqual(res_c["total_debt_cent"], 12000)
        for k, v in sub_c["expected"].items():
            if k in res_c:
                self.assertEqual(res_c[k], v)

    def test_credit_card_direct_income_100_and_limits(self) -> None:
        c = self.cases["credit_card_direct_income_100_and_limits"]
        inc_case = c["direct_income_100"]
        res = replay_credit_card_cycle(
            inc_case["statement_balance_cent"],
            inc_case["statement_due_cent"],
            inc_case["post_statement_events"],
        )
        self.assertEqual(res["income_offset_cent"], 10000)
        self.assertEqual(res["remaining_due_cent"], 0)
        self.assertEqual(res["cash_repaid_cent"], 0)
        self.assertEqual(res["adj_reduced_cent"], 0)
        self.assertEqual(res["total_debt_cent"], 0)
        for k, v in inc_case["expected"].items():
            if k in res:
                self.assertEqual(res[k], v)

        # Verify limit edge cases
        for lim in c["limit_edge_cases"]:
            limit_c = lim["credit_limit_cent"]
            bal_c = lim["balance_cent"]
            debt = max(0, -bal_c)
            avail = max(0, limit_c - debt)
            self.assertEqual(avail, lim["expected_available_credit_cent"])
            ratio = 0.0 if limit_c == 0 else min(1.0, debt / limit_c)
            self.assertAlmostEqual(ratio, lim["expected_utilization_ratio_capped"], places=6)

    def test_credit_card_jan31_plus_28_same_day_and_overdue(self) -> None:
        c = self.cases["credit_card_jan31_plus_28_same_day_and_overdue"]
        s1 = parse_biz_date(c["cycle1_statement_date"])
        due1 = compute_due_date_for_statement(s1, c["due_day_rule"])
        self.assertEqual(due1.isoformat(), "2025-02-28")
        self.assertEqual(due1.isoformat(), c["expected"]["cycle1_due_date"])
        self.assertEqual(due1.isoformat(), c["expected"]["cycle2_statement_date"])
        self.assertEqual(
            (due1 - parse_biz_date(c["countdown_check_date"])).days,
            c["expected"]["countdown_days"],
        )
        self.assertEqual(
            (parse_biz_date(c["overdue_check_date"]) - due1).days,
            c["expected"]["overdue_days"],
        )

    def test_credit_card_interest_free_tie_breaking(self) -> None:
        c = self.cases["credit_card_interest_free_tie_breaking"]
        p_date = parse_biz_date(c["purchase_date"])
        eligible = []
        for card in c["cards"]:
            if card["archived"] or card["statement_day"] is None or card["due_day_rule"] is None:
                continue
            days = compute_interest_free_days(
                p_date, card["statement_day"], card["due_day_rule"], card["statement_day_inclusion"]
            )
            eligible.append((card["id"], days, card["credit_limit_cent"], card["name"]))

        # Sort by days DESC, credit_limit_cent DESC (nulls last), name ASC
        eligible.sort(
            key=lambda x: (
                -x[1],
                0 if x[2] is not None else 1,
                -(x[2] if x[2] is not None else 0),
                x[3],
            )
        )
        computed_ranking = [{"id": x[0], "interest_free_days": x[1]} for x in eligible]
        self.assertEqual(computed_ranking, c["expected_ranking"])
        self.assertEqual(computed_ranking[0]["id"], c["expected_winner_id"])

    def test_member_exit_rejoin_exit_delete_ledger(self) -> None:
        c = self.cases["member_exit_rejoin_exit_delete_ledger"]
        exp = c["expected"]
        self.assertEqual(exp["step1_bob_acc_balance_cent"], exp["initial_bob_acc_balance_cent"])
        self.assertEqual(exp["step1_bob_plan_saved_cent"], exp["initial_bob_plan_saved_cent"])
        self.assertEqual(exp["step2_rejoin_bob_acc_balance_cent"], exp["initial_bob_acc_balance_cent"])
        self.assertEqual(exp["step3_second_exit_bob_archive_count"], 3)
        self.assertEqual(exp["step3_second_exit_bob_acc_balance_cent"], exp["initial_bob_acc_balance_cent"])
        self.assertEqual(exp["step4_delete_carol_transfer_ledger_id"], None)
        self.assertEqual(exp["step4_delete_carol_recurring_paused_reason"], "ledger_deleted")
        self.assertEqual(exp["step4_delete_carol_recurring_ledger_id"], None)
        self.assertEqual(exp["step4_delete_carol_recurring_category_id"], None)

    def test_saving_plan_capped_overall_progress(self) -> None:
        c = self.cases["saving_plan_capped_overall_progress"]
        as_of = parse_biz_date(c["as_of_date"])
        active_plans = [p for p in c["plans"] if p["status"] == "active"]
        saved_by_plan = {p["id"]: 0 for p in c["plans"]}
        future_by_plan = {p["id"]: 0 for p in c["plans"]}

        plan_map = {p["id"]: p for p in c["plans"]}
        for dep in c["deposits"]:
            pid = dep.get("saving_plan_id")
            if not pid:
                continue
            p = plan_map[pid]
            d = parse_biz_date(dep["biz_date"])
            if d < parse_biz_date(p["start_date"]):
                continue
            if p.get("end_date") and d > parse_biz_date(p["end_date"]):
                continue
            if d > as_of:
                future_by_plan[pid] += dep["amount_cent"]
            else:
                saved_by_plan[pid] += dep["amount_cent"]

        total_saved = sum(saved_by_plan[p["id"]] for p in active_plans)
        total_target = sum(p["target_amount_cent"] for p in active_plans)
        total_capped = sum(min(saved_by_plan[p["id"]], p["target_amount_cent"]) for p in active_plans)
        overall_ratio = total_capped / total_target if total_target > 0 else 0.0

        exp = c["expected"]
        self.assertEqual(total_saved, exp["total_active_saved_cent"])
        self.assertEqual(total_target, exp["total_active_target_cent"])
        self.assertEqual(total_capped, exp["total_active_capped_saved_cent"])
        self.assertAlmostEqual(overall_ratio, exp["overall_progress_ratio"], places=6)
        self.assertAlmostEqual(overall_ratio, 0.50, places=6)
        self.assertEqual(future_by_plan["plan_b"], exp["plan_b_future_deposit_cent"])

    def test_search_rejoin_dedup_and_transfer_category_empty(self) -> None:
        c = self.cases["search_rejoin_dedup_and_transfer_category_empty"]
        records = c["records"]
        # Dedup Form 2 & Form 4 when searching rejoined ledger + personal records
        form4_origins = {
            (r["origin_ledger_id"], r["origin_transaction_id"])
            for r in records
            if r["scope"] == "user" and r.get("origin_transaction_id")
        }
        deduped = [
            r for r in records
            if not (r["scope"] == "ledger" and r.get("author_detached") and (r["ledger_id"], r["id"]) in form4_origins)
        ]
        self.assertEqual(
            sorted(r["id"] for r in deduped),
            sorted(c["expected"]["query_rejoined_plus_personal_ids"]),
        )
        income_total = sum(r["amount_cent"] for r in deduped if r["type"] == "income")
        self.assertEqual(income_total, c["expected"]["query_rejoined_plus_personal_income_cent"])
        self.assertEqual(c["expected"]["query_transfer_and_category_ids"], [])

    def test_recurring_task_date_rules_and_catchup(self) -> None:
        c = self.cases["recurring_task_date_rules_and_catchup"]
        # Monthly 31st across Jan..May 2025
        m_dates = [clamp_day(2025, m, 31).isoformat() for m in range(1, 6)]
        self.assertEqual(m_dates, c["monthly_31st_2025_jan_to_may"])
        # Yearly Feb 29 across 2024..2028
        y_dates = [clamp_day(y, 2, 29).isoformat() for y in range(2024, 2029)]
        self.assertEqual(y_dates, c["yearly_feb29_2024_to_2028"])
        # Downtime 40 daily occurrences split into <= 31 per batch
        catchup = c["downtime_daily_catchup"]
        start = parse_biz_date(catchup["next_run_at"])
        today = parse_biz_date(catchup["recovery_date"])
        total_due = (today - start).days + 1
        self.assertEqual(total_due, 40)
        batches = []
        rem = total_due
        while rem > 0:
            take = min(31, rem)
            batches.append(take)
            rem -= take
        self.assertEqual(batches, catchup["expected_batch_sizes"])
        self.assertEqual((today + datetime.timedelta(days=1)).isoformat(), catchup["expected_next_run_at_after"])


class TestSyncConcurrencyFixtures(unittest.TestCase):
    """Slice 4: Sync dependency scheduling, consistent view migration, conflict staging, and concurrency invariants."""

    @classmethod
    def setUpClass(cls) -> None:
        path = CONTRACTS_DIR / "fixtures" / "sync-concurrency-fixtures.json"
        if not path.exists():
            raise FileNotFoundError(f"Missing sync/concurrency fixtures: {path}")
        cls.data = json.loads(path.read_text(encoding="utf-8"))
        cls.scenarios = cls.data["scenarios"]

    def test_offline_create_account_spend_archive_topological_order(self) -> None:
        s = self.scenarios["offline_create_account_spend_archive"]
        items = {it["outbox_id"]: it for it in s["outbox_items"]}
        # Independent topological sort verifying depends_on DAG
        order: List[str] = []
        done: Set[str] = set()
        while len(order) < len(items):
            ready = [
                oid for oid, it in items.items()
                if oid not in done and all(dep in done for dep in it["depends_on"])
            ]
            self.assertTrue(ready, "Cyclic or broken depends_on graph")
            ready.sort()
            order.append(ready[0])
            done.add(ready[0])
        self.assertEqual(order, s["expected_dependency_push_order"])
        # Verify naive user-scope-first ordering would archive before spend
        naive_order = [
            it["outbox_id"] for it in s["outbox_items"] if it["scope"] == "user"
        ] + [
            it["outbox_id"] for it in s["outbox_items"] if it["scope"] == "ledger"
        ]
        self.assertEqual(naive_order, s["naive_user_first_broken_order"])
        self.assertEqual(s["naive_user_first_failure_error_code"], "ACCOUNT_ARCHIVED")

    def test_migration_four_read_timings_no_fk_gap(self) -> None:
        s = self.scenarios["migration_four_read_timings_no_fk_gap"]
        timings = s["four_read_timings"]
        self.assertEqual(len(timings), 4)
        observed = {t["timing"]: t["observed_account_spend_cent"] for t in timings}
        self.assertEqual(observed["A_old_B_old"], 10000)
        self.assertEqual(observed["A_old_B_new"], 20000)
        self.assertEqual(observed["A_new_B_old"], 0)
        self.assertEqual(observed["A_new_B_new"], 10000)
        forbidden = [t["timing"] for t in timings if not t["consistent"]]
        self.assertEqual(sorted(forbidden), ["A_new_B_old", "A_old_B_new"])
        self.assertEqual(s["sync_round_allowed_observed_spend_cents"], [10000])

    def test_conflict_references_unsynced_account_b(self) -> None:
        s = self.scenarios["conflict_references_unsynced_account_b"]
        self.assertFalse(s["expected"]["write_server_record_immediately_before_round"])
        self.assertTrue(s["expected"]["stage_server_record_until_sync_round_commit"])
        self.assertEqual(s["expected"]["sqlite_foreign_key_violations"], 0)
        self.assertEqual(s["push_conflict_receipt"]["error_code"], "BASE_SEQ_CONFLICT")
        self.assertNotIn(
            s["push_conflict_receipt"]["server_record"]["account_id"],
            s["device2_initial_local_account_ids"],
        )

    def test_concurrent_refund_overlimit(self) -> None:
        s = self.scenarios["concurrent_refund_overlimit"]
        orig_amt = s["original_expense_amount_cent"]
        req1 = s["concurrent_requests"][0]["amount_cent"]
        req2 = s["concurrent_requests"][1]["amount_cent"]
        self.assertGreater(req1 + req2, orig_amt)
        self.assertEqual(s["expected"]["max_accepted_count"], 1)
        self.assertEqual(s["expected"]["loser_error_code"], "REFUND_AMOUNT_EXCEEDS_ORIGINAL")
        self.assertFalse(s["expected"]["loser_retryable"])
        self.assertTrue(s["expected"]["loser_rolls_back_local_optimistic_create"])

    def test_keep_local_tombstone_clear_replay_and_stale_reconcile(self) -> None:
        kl = self.scenarios["keep_local_new_mutation_id_and_tombstone_collision"]
        self.assertNotEqual(kl["original_mutation_id"], kl["keep_local_retry_mutation_id"])
        self.assertEqual(kl["tombstone_allowed_resolutions"], ["discard", "save_as_new_record"])
        self.assertFalse(kl["tombstone_allow_keep_local_overwrite"])

        clr = self.scenarios["clear_ledger_command_replay_and_stale_content_epoch"]
        self.assertTrue(clr["replay_response"]["idempotent_replay"])
        self.assertTrue(clr["expected"]["post_clear_new_txn_preserved"])
        self.assertEqual(clr["expected"]["stale_offline_draft_error_code"], "CONTENT_EPOCH_MISMATCH")
        self.assertEqual(clr["expected"]["stale_recurring_task_error_code"], "CONTENT_EPOCH_MISMATCH")

        rec = self.scenarios["stale_reconciliation_baseline_non_overridable"]
        self.assertEqual(rec["expected"]["error_code"], "ACCOUNT_BALANCE_VERSION_MISMATCH")
        self.assertFalse(rec["expected"]["allow_keep_local_override"])
        self.assertEqual(rec["expected"]["server_true_balance_cent"], 7000)


CSV_CANONICAL_HEADER = [
    "amount",
    "biz_date",
    "biz_time",
    "type",
    "account_name",
    "to_account_name",
    "linked_ledger_name",
    "linked_ledger_id",
    "category_path",
    "refund_original_key",
    "saving_plan_name",
    "note",
    "source",
    "import_source_id",
]

CSV_AMOUNT_RE = re.compile(r"^\d+\.\d{2}$")
FORMULA_NEEDS_ESCAPE_RE = re.compile(r"^'*[=+\-@\t\r]")
FORMULA_NEEDS_UNESCAPE_RE = re.compile(r"^'+[=+\-@\t\r]")
FORMULA_DANGEROUS_START_RE = re.compile(r"^[=+\-@\t\r]")


def csv_escape_formula(val: str) -> str:
    if FORMULA_NEEDS_ESCAPE_RE.match(val):
        return "'" + val
    return val


def csv_unescape_formula(val: str) -> str:
    if FORMULA_NEEDS_UNESCAPE_RE.match(val):
        return val[1:]
    return val


def csv_encode_category_path(level1: str, level2: Optional[str] = None) -> str:
    def esc(seg: str) -> str:
        return seg.replace("\\", "\\\\").replace("/", "\\/")

    if level2 is None:
        return esc(level1)
    return f"{esc(level1)}/{esc(level2)}"


def csv_decode_category_path(encoded: str) -> Tuple[str, Optional[str]]:
    if not encoded:
        raise ValueError("Empty category path")
    segments: List[str] = []
    buf: List[str] = []
    i = 0
    n = len(encoded)
    while i < n:
        ch = encoded[i]
        if ch == "\\":
            if i + 1 >= n or encoded[i + 1] not in ("\\", "/"):
                raise ValueError(f"Invalid escape sequence in category_path: {encoded!r}")
            buf.append(encoded[i + 1])
            i += 2
        elif ch == "/":
            segments.append("".join(buf))
            buf = []
            i += 1
        else:
            buf.append(ch)
            i += 1
    segments.append("".join(buf))
    if len(segments) == 1:
        return (segments[0], None)
    if len(segments) == 2 and segments[0] and segments[1]:
        return (segments[0], segments[1])
    raise ValueError(f"Category path must have 1 or 2 non-empty segments: {encoded!r}")


def parse_amount_to_cent(amount_str: str) -> int:
    if not CSV_AMOUNT_RE.match(amount_str):
        raise ValueError(f"Invalid CSV amount format: {amount_str!r}")
    yuan_s, fen_s = amount_str.split(".")
    cents = int(yuan_s) * 100 + int(fen_s)
    if not (1 <= cents <= 99_999_999_999):
        raise ValueError(f"CSV amount out of bounds: {cents}")
    return cents


class TestCsvFixtures(unittest.TestCase):
    """Slice 5: 4 CSV benchmark files, RFC 4180 parsing, reversible category/formula escaping, and effective_key rules."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.csv_dir = CONTRACTS_DIR / "fixtures" / "csv"
        manifest_path = cls.csv_dir / "csv-fixtures-manifest.json"
        if not manifest_path.exists():
            raise FileNotFoundError(f"Missing CSV manifest: {manifest_path}")
        cls.manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

    def _read_csv_rows(self, filename: str) -> List[Tuple[int, Dict[str, str]]]:
        path = self.csv_dir / filename
        self.assertTrue(path.exists(), f"Missing CSV fixture file: {path}")
        raw = path.read_text(encoding="utf-8-sig")
        reader = csv.reader(io.StringIO(raw, newline=""))
        rows = list(reader)
        self.assertGreaterEqual(len(rows), 2, f"{filename} must have header + >=1 data rows")
        self.assertEqual(rows[0], CSV_CANONICAL_HEADER, f"Header mismatch in {filename}")
        out: List[Tuple[int, Dict[str, str]]] = []
        for idx, row in enumerate(rows[1:], start=2):
            self.assertEqual(
                len(row),
                len(CSV_CANONICAL_HEADER),
                f"Column count mismatch in {filename} line {idx}",
            )
            out.append((idx, dict(zip(CSV_CANONICAL_HEADER, row))))
        return out

    def test_reversible_category_path_and_formula_bijections(self) -> None:
        # Exact zero-collision case from docs/design.md §17-9
        enc_slash = csv_encode_category_path("a/b", None)
        enc_backslash_child = csv_encode_category_path("a\\", "b")
        self.assertEqual(enc_slash, r"a\/b")
        self.assertEqual(enc_backslash_child, r"a\\/b")
        self.assertNotEqual(enc_slash, enc_backslash_child)
        self.assertEqual(csv_decode_category_path(enc_slash), ("a/b", None))
        self.assertEqual(csv_decode_category_path(enc_backslash_child), ("a\\", "b"))

        # Formula injection bijectivity including literal leading apostrophe
        samples = [
            "=SUM(A1:A2)",
            "+100 bonus",
            "-discount",
            "@alice",
            "\ttabbed",
            "\rreturn",
            "'=already_quoted_formula",
            "'normal quote",
            "普通中文备注",
        ]
        for s in samples:
            escaped = csv_escape_formula(s)
            self.assertIsNone(
                FORMULA_DANGEROUS_START_RE.match(escaped),
                f"Formula-dangerous start leaked after escape: {escaped!r}",
            )
            self.assertEqual(csv_unescape_formula(escaped), s)

    def test_all_four_csv_files_exist_and_parse_rfc4180(self) -> None:
        files = self.manifest["files"]
        self.assertEqual(len(files), 4)
        for entry in files:
            rows = self._read_csv_rows(entry["filename"])
            self.assertEqual(len(rows), entry["expected_data_row_count"], entry["filename"])
            for line_no, r in rows:
                parse_amount_to_cent(r["amount"])
                parse_biz_date(r["biz_date"])
                if r["biz_time"]:
                    self.assertRegex(r["biz_time"], r"^([01][0-9]|2[0-3]):[0-5][0-9]$")
                self.assertIn(r["type"], ("支出", "收入", "转账", "退款"))
                # Verify zero unescaped formula-injection cells in exported text fields
                for text_col in ("account_name", "to_account_name", "linked_ledger_name", "saving_plan_name", "note"):
                    self.assertIsNone(
                        FORMULA_DANGEROUS_START_RE.match(r[text_col]),
                        f"Unescaped formula char in {entry['filename']} line {line_no} col {text_col}: {r[text_col]!r}",
                    )

    def test_csv_01_manual_and_out_of_order_multi_refund_graph(self) -> None:
        rows = self._read_csv_rows("01-manual-and-multi-refund.csv")
        by_key = {r["import_source_id"]: (ln, r) for ln, r in rows}
        # Confirm at least one refund precedes its original expense in line order!
        out_of_order_found = False
        refund_sum_by_orig: Dict[str, int] = {}
        for ln, r in rows:
            if r["type"] == "退款":
                orig_key = r["refund_original_key"]
                self.assertIn(orig_key, by_key, f"Missing refund original key {orig_key}")
                orig_ln, orig_row = by_key[orig_key]
                self.assertEqual(orig_row["type"], "支出")
                self.assertGreaterEqual(r["biz_date"], orig_row["biz_date"])
                if ln < orig_ln:
                    out_of_order_found = True
                refund_sum_by_orig[orig_key] = refund_sum_by_orig.get(orig_key, 0) + parse_amount_to_cent(r["amount"])
        self.assertTrue(out_of_order_found, "CSV 01 must test out-of-order refund preceding original expense")
        for orig_key, total_ref in refund_sum_by_orig.items():
            orig_cent = parse_amount_to_cent(by_key[orig_key][1]["amount"])
            self.assertLessEqual(total_ref, orig_cent)

    def test_csv_02_income_transfer_saving_plan_and_linked_ledger_id(self) -> None:
        rows = self._read_csv_rows("02-income-transfer-saving-plan.csv")
        types = {r["type"] for _, r in rows}
        self.assertIn("收入", types)
        self.assertIn("转账", types)
        has_disambiguated = any(
            r["type"] == "转账" and r["linked_ledger_name"] and r["linked_ledger_id"]
            for _, r in rows
        )
        has_unattached = any(
            r["type"] == "转账" and not r["linked_ledger_name"] and not r["linked_ledger_id"]
            for _, r in rows
        )
        has_saving_plan = any(bool(r["saving_plan_name"]) for _, r in rows)
        self.assertTrue(has_disambiguated)
        self.assertTrue(has_unattached)
        self.assertTrue(has_saving_plan)

    def test_csv_03_soft_delete_archived_and_category_escaping_zero_collision(self) -> None:
        rows = self._read_csv_rows("03-soft-delete-archived-and-category-escaping.csv")
        decoded_paths = [
            csv_decode_category_path(r["category_path"])
            for _, r in rows
            if r["category_path"]
        ]
        self.assertIn(("a/b", None), decoded_paths)
        self.assertIn(("a\\", "b"), decoded_paths)
        # Ensure manifest documents soft-deleted key skip + archived reference expectations
        f3 = next(f for f in self.manifest["files"] if f["filename"] == "03-soft-delete-archived-and-category-escaping.csv")
        self.assertIn("soft_deleted_existing_key", f3)
        self.assertIn("archived_account_reference_key", f3)

    def test_csv_04_shared_masked_formula_injection_mixed_source_and_conflict(self) -> None:
        rows = self._read_csv_rows("04-shared-masked-formula-injection-and-conflicts.csv")
        by_line = {ln: r for ln, r in rows}
        f4 = next(f for f in self.manifest["files"] if f["filename"] == "04-shared-masked-formula-injection-and-conflicts.csv")

        # Formula injection unescaping verification
        for check in f4["formula_unescape_checks"]:
            raw_note = by_line[check["line_number"]]["note"]
            self.assertEqual(csv_unescape_formula(raw_note), check["expected_decoded_note"])

        # Shared masked row has empty account_name and empty saving_plan_name
        masked_ln = f4["shared_masked_line_number"]
        self.assertEqual(by_line[masked_ln]["account_name"], "")
        self.assertEqual(by_line[masked_ln]["saving_plan_name"], "")

        # Conflict row: same effective_key as DB row but ONLY refund_original_key changed
        conflict_ln = f4["same_key_changed_refund_original_line_number"]
        conflict_row = by_line[conflict_ln]
        self.assertEqual(conflict_row["type"], "退款")
        self.assertEqual(conflict_row["import_source_id"], f4["same_key_conflict_effective_key"])
        self.assertNotEqual(
            conflict_row["refund_original_key"],
            f4["db_existing_refund_original_key"],
        )


def validate_against_schema(
    root_spec: Dict[str, Any], schema: Dict[str, Any], value: Any, path: str = "$"
) -> List[str]:
    """Lightweight strict OpenAPI 3.1 JSON Schema validator (zero external deps)."""
    errors: List[str] = []
    if "$ref" in schema:
        target = resolve_ref(root_spec, schema["$ref"])
        return validate_against_schema(root_spec, target, value, path)

    if "oneOf" in schema:
        matches = 0
        sub_errors: List[List[str]] = []
        for branch in schema["oneOf"]:
            b_errs = validate_against_schema(root_spec, branch, value, path)
            if not b_errs:
                matches += 1
            else:
                sub_errors.append(b_errs)
        if matches != 1:
            errors.append(f"{path}: expected exactly 1 oneOf branch match, got {matches} (sample errs: {sub_errors[:2]})")
        return errors

    expected_type = schema.get("type")
    if expected_type is not None:
        allowed_types = expected_type if isinstance(expected_type, list) else [expected_type]
        matched_type = False
        for t in allowed_types:
            if t == "null" and value is None:
                matched_type = True
            elif t == "boolean" and isinstance(value, bool):
                matched_type = True
            elif t == "integer" and isinstance(value, int) and not isinstance(value, bool):
                matched_type = True
            elif t == "number" and isinstance(value, (int, float)) and not isinstance(value, bool):
                matched_type = True
            elif t == "string" and isinstance(value, str):
                matched_type = True
            elif t == "array" and isinstance(value, list):
                matched_type = True
            elif t == "object" and isinstance(value, dict):
                matched_type = True
        if not matched_type:
            errors.append(f"{path}: value {value!r} does not match type {expected_type!r}")
            return errors

    if value is None:
        return errors

    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{path}: value {value!r} not in enum {schema['enum']!r}")

    if isinstance(value, str):
        if "minLength" in schema and len(value) < schema["minLength"]:
            errors.append(f"{path}: string length {len(value)} < minLength {schema['minLength']}")
        if "maxLength" in schema and len(value) > schema["maxLength"]:
            errors.append(f"{path}: string length {len(value)} > maxLength {schema['maxLength']}")
        if "pattern" in schema and not re.match(schema["pattern"], value):
            errors.append(f"{path}: string {value!r} fails pattern {schema['pattern']!r}")

    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if "minimum" in schema and value < schema["minimum"]:
            errors.append(f"{path}: {value} < minimum {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            errors.append(f"{path}: {value} > maximum {schema['maximum']}")

    if isinstance(value, list):
        if "minItems" in schema and len(value) < schema["minItems"]:
            errors.append(f"{path}: array len {len(value)} < minItems {schema['minItems']}")
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            errors.append(f"{path}: array len {len(value)} > maxItems {schema['maxItems']}")
        if "items" in schema:
            for idx, item in enumerate(value):
                errors.extend(validate_against_schema(root_spec, schema["items"], item, f"{path}[{idx}]"))

    if isinstance(value, dict):
        props = schema.get("properties", {})
        for req_key in schema.get("required", []):
            if req_key not in value:
                errors.append(f"{path}: missing required property '{req_key}'")
        add_props = schema.get("additionalProperties", True)
        for k, v in value.items():
            if k in props:
                errors.extend(validate_against_schema(root_spec, props[k], v, f"{path}.{k}"))
            else:
                if add_props is False:
                    errors.append(f"{path}: unexpected additionalProperty '{k}'")
                elif isinstance(add_props, dict):
                    errors.extend(validate_against_schema(root_spec, add_props, v, f"{path}.{k}"))

    return errors


class TestJsonSerializationFixtures(unittest.TestCase):
    """Slice 6: Validate all shared JSON request/response fixtures directly against OpenAPI 3.1 schemas."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.spec = load_yaml(OPENAPI_PATH)
        path = CONTRACTS_DIR / "fixtures" / "json-serialization-fixtures.json"
        if not path.exists():
            raise FileNotFoundError(f"Missing JSON serialization fixtures: {path}")
        cls.data = json.loads(path.read_text(encoding="utf-8"))

    def test_all_shared_json_fixtures_match_openapi_schemas(self) -> None:
        samples = self.data["samples"]
        self.assertGreaterEqual(len(samples), 18, "Expected broad request/response fixture coverage")
        covered_schemas: Set[str] = set()
        for sample in samples:
            schema_name = sample["schema"]
            schema_ref = f"#/components/schemas/{schema_name}"
            schema = resolve_ref(self.spec, schema_ref)
            errs = validate_against_schema(self.spec, schema, sample["payload"], sample["id"])
            self.assertEqual(errs, [], f"Schema validation errors for {sample['id']} ({schema_name}):\n" + "\n".join(errs))
            covered_schemas.add(schema_name)

        required_schemas = {
            "MetaResponse",
            "RegisterRequest",
            "AuthRegisterResponse",
            "SyncHandshakeRequest",
            "SyncHandshakeResponse",
            "SyncPushRequest",
            "SyncPushResponse",
            "SyncRoundResponse",
            "SyncPullUserResponse",
            "SyncPullLedgerResponse",
            "CreateLedgerCommandRequest",
            "JoinLedgerCommandRequest",
            "UpdateLedgerCommandRequest",
            "DestructiveLedgerCommandRequest",
            "MigrateLedgerCommandRequest",
            "CreateAccountAdjustmentRequest",
            "AccountAdjustmentResponse",
            "SavingPlanDto",
            "RecurringTaskDto",
            "CsvPrecheckResponse",
            "CsvImportResponse",
            "ErrorResponse",
        }
        missing = required_schemas - covered_schemas
        self.assertEqual(missing, set(), f"Missing JSON fixture coverage for schemas: {missing}")

    def test_64bit_boundary_and_four_transaction_forms_present(self) -> None:
        raw_text = (CONTRACTS_DIR / "fixtures" / "json-serialization-fixtures.json").read_text(encoding="utf-8")
        # Must exercise max 64-bit seq string & max single amount 99,999,999,999
        self.assertIn("9223372036854775807", raw_text)
        self.assertIn("99999999999", raw_text)
        # Must exercise masked shared ledger projection (account_masked: true) & frozen history (author_detached: true)
        self.assertIn('"account_masked": true', raw_text)
        self.assertIn('"author_detached": true', raw_text)


class TestToolchainMatrix(unittest.TestCase):
    """Slice 7: Locked toolchain matrix completeness check."""

    def test_toolchain_matrix_complete(self) -> None:
        tc_path = CONTRACTS_DIR / "toolchain-matrix.md"
        self.assertTrue(tc_path.exists(), f"Missing {tc_path}")
        tc = tc_path.read_text(encoding="utf-8")
        required_toolchain_markers = [
            "Spring Boot",
            "4.1.4",
            "OpenJDK 21",
            "/opt/homebrew/opt/openjdk@21",
            "Maven 3.9.16",
            "mvnw",
            "PostgreSQL 16",
            "flyway-database-postgresql",
            "Testcontainers 2.x",
            "Flutter 3.50.3",
            "Dart 3.14.3",
            "/Users/kyle/development/flutter/bin/flutter",
            "drift 2.36.0",
            "升级",
        ]
        for marker in required_toolchain_markers:
            self.assertIn(marker, tc, f"toolchain-matrix.md missing marker: {marker}")


if __name__ == "__main__":
    unittest.main()
