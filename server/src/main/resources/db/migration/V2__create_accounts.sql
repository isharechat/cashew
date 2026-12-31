-- Cashew (钱小满) v1.0 — V2 Personal-Domain Accounts (PostgreSQL 16)
-- Covers: accounts table with 3 account groups (fund|credit|prepaid), 29 preset sub_types,
--         trimmed active name uniqueness per user_id, opening_balance_cent + opening_effective_date,
--         independent account_balance_version tracking, and nullable credit card field placeholders.

CREATE TABLE accounts (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    account_group VARCHAR(16) NOT NULL CHECK (account_group IN ('fund', 'credit', 'prepaid')),
    sub_type VARCHAR(32) NOT NULL CHECK (
        sub_type IN (
            'cash', 'wechat', 'wechat_lingqiantong', 'alipay', 'yuebao', 'yulibao',
            'xiaohebao', 'unionpay', 'bank_card', 'qq_wallet', 'jd_finance', 'ecny',
            'huawei_pay', 'pdd_wallet', 'paypal', 'other_fund',
            'credit_card', 'huabei', 'jiebei', 'jd_baitiao', 'meituan_yuefu',
            'douyin_yuefu', 'wechat_fenfu', 'other_credit',
            'transit_card', 'meal_card', 'phone_credit', 'membership_card', 'other_prepaid'
        )
    ),
    icon_key VARCHAR(64) NOT NULL CHECK (icon_key = btrim(icon_key) AND length(icon_key) > 0),
    name VARCHAR(64) NOT NULL CHECK (name = btrim(name) AND length(name) > 0),
    note VARCHAR(200),
    include_in_net_worth BOOLEAN NOT NULL DEFAULT TRUE,
    opening_balance_cent BIGINT NOT NULL DEFAULT 0 CHECK (opening_balance_cent BETWEEN -99999999999 AND 99999999999),
    opening_effective_date DATE,
    account_balance_version BIGINT NOT NULL DEFAULT 1 CHECK (account_balance_version >= 1),
    sort INTEGER NOT NULL DEFAULT 0,
    credit_limit_cent BIGINT CHECK (credit_limit_cent IS NULL OR credit_limit_cent BETWEEN 0 AND 99999999999),
    statement_day SMALLINT CHECK (statement_day IS NULL OR statement_day BETWEEN 1 AND 31),
    due_day_rule_type VARCHAR(32) CHECK (due_day_rule_type IS NULL OR due_day_rule_type IN ('fixed_day', 'days_after_statement')),
    due_day_rule_value SMALLINT CHECK (due_day_rule_value IS NULL OR due_day_rule_value BETWEEN 1 AND 31),
    statement_day_inclusion VARCHAR(32) CHECK (statement_day_inclusion IS NULL OR statement_day_inclusion IN ('previous_cycle', 'next_cycle')),
    debt_baseline_state VARCHAR(32) CHECK (debt_baseline_state IS NULL OR debt_baseline_state IN ('pending_split', 'confirmed')),
    baseline_statement_date DATE,
    opening_billed_debt_cent BIGINT CHECK (opening_billed_debt_cent IS NULL OR opening_billed_debt_cent BETWEEN 0 AND 99999999999),
    archived_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1),
    CONSTRAINT chk_accounts_credit_fields_only_credit CHECK (
        account_group = 'credit' OR (
            credit_limit_cent IS NULL
            AND statement_day IS NULL
            AND due_day_rule_type IS NULL
            AND due_day_rule_value IS NULL
            AND statement_day_inclusion IS NULL
            AND debt_baseline_state IS NULL
            AND baseline_statement_date IS NULL
            AND opening_billed_debt_cent IS NULL
        )
    ),
    CONSTRAINT chk_accounts_due_day_rule_pair CHECK (
        (due_day_rule_type IS NULL AND due_day_rule_value IS NULL)
        OR (due_day_rule_type = 'fixed_day' AND due_day_rule_value BETWEEN 1 AND 31)
        OR (due_day_rule_type = 'days_after_statement' AND due_day_rule_value BETWEEN 1 AND 28)
    ),
    CONSTRAINT chk_accounts_opening_billed_debt_bound CHECK (
        opening_billed_debt_cent IS NULL
        OR opening_billed_debt_cent <= GREATEST(0, -opening_balance_cent)
    )
);

CREATE UNIQUE INDEX uq_accounts_user_active_name
    ON accounts (user_id, name)
    WHERE deleted_at IS NULL;

CREATE INDEX idx_accounts_user_seq ON accounts (user_id, last_seq);
CREATE INDEX idx_accounts_user_active_sort ON accounts (user_id, sort, created_at, id) WHERE deleted_at IS NULL;
