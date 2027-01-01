-- Cashew (钱小满) v1.0 — V16 Investment Wealth Account Group & Offline Valuations
-- Expands accounts to 3 groups: fund | credit | investment
--   investment: stock, fund, gold, other_wealth
-- Adds personal-domain account_valuations (offline-syncable market value re-estimation).

ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_account_group_check;
ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_sub_type_check;

ALTER TABLE accounts
    ADD CONSTRAINT accounts_account_group_check
        CHECK (account_group IN ('fund', 'credit', 'investment'));

ALTER TABLE accounts
    ADD CONSTRAINT accounts_sub_type_check
        CHECK (
            sub_type IN (
                'cash', 'wechat', 'alipay', 'bank_card',
                'credit_card', 'huabei', 'jiebei', 'jd_baitiao',
                'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu',
                'stock', 'fund', 'gold', 'other_wealth'
            )
        );

CREATE TABLE account_valuations (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    account_id UUID NOT NULL REFERENCES accounts(id),
    delta_cent BIGINT NOT NULL CHECK (delta_cent <> 0),
    target_balance_cent BIGINT NOT NULL CHECK (target_balance_cent BETWEEN -99999999999 AND 99999999999),
    effective_date DATE NOT NULL,
    reason VARCHAR(200),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1)
);

CREATE INDEX idx_account_valuations_account_seq ON account_valuations (account_id, last_seq);
CREATE INDEX idx_account_valuations_user_seq ON account_valuations (user_id, last_seq);
