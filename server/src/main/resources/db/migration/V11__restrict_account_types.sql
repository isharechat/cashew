-- Cashew (钱小满) v1.0 — V11 Restrict Account Groups & Sub-Types
-- Keeps V1-V10 checksums intact while tightening accounts to 2 groups (fund|credit)
-- and 11 preset sub_types:
--   fund:   cash, wechat, alipay, bank_card
--   credit: credit_card, huabei, jiebei, jd_baitiao, meituan_yuefu, douyin_yuefu, wechat_fenfu

ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_account_group_check;
ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_sub_type_check;

UPDATE accounts
SET account_group = 'fund',
    sub_type = 'cash',
    icon_key = 'cash'
WHERE account_group = 'prepaid'
   OR (account_group = 'fund' AND sub_type NOT IN ('cash', 'wechat', 'alipay', 'bank_card'));

UPDATE accounts
SET sub_type = 'credit_card',
    icon_key = 'bank_cmb'
WHERE account_group = 'credit'
  AND sub_type NOT IN (
      'credit_card', 'huabei', 'jiebei', 'jd_baitiao',
      'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu'
  );

ALTER TABLE accounts
    ADD CONSTRAINT accounts_account_group_check
        CHECK (account_group IN ('fund', 'credit'));

ALTER TABLE accounts
    ADD CONSTRAINT accounts_sub_type_check
        CHECK (
            sub_type IN (
                'cash', 'wechat', 'alipay', 'bank_card',
                'credit_card', 'huabei', 'jiebei', 'jd_baitiao',
                'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu'
            )
        );
