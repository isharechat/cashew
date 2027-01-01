-- Cashew (钱小满) v1.0 — V17 Allow investment accounts in group/sub_type pairing constraint
-- V14 的 chk_accounts_group_sub_type_pair 只覆盖 fund/credit，V16 扩展第三分组后需同步放开 investment，
-- 否则投资理财账户（stock/fund/gold/other_wealth）在服务端写入时会违反该约束。

ALTER TABLE accounts DROP CONSTRAINT IF EXISTS chk_accounts_group_sub_type_pair;

ALTER TABLE accounts
    ADD CONSTRAINT chk_accounts_group_sub_type_pair CHECK (
        (account_group = 'fund' AND sub_type IN ('cash', 'wechat', 'alipay', 'bank_card'))
        OR (account_group = 'credit' AND sub_type IN (
            'credit_card', 'huabei', 'jiebei', 'jd_baitiao',
            'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu'
        ))
        OR (account_group = 'investment' AND sub_type IN ('stock', 'fund', 'gold', 'other_wealth'))
    );
