package com.cashew.account;

import java.util.Map;
import java.util.Set;

/**
 * Canonical 3-group account sub-type catalog matching docs/design.md §5.3 & docs/contracts/openapi.yaml.
 */
public final class AccountGroupSubTypeCatalog {

    public static final String GROUP_FUND = "fund";
    public static final String GROUP_CREDIT = "credit";
    public static final String GROUP_INVESTMENT = "investment";

    private static final Map<String, Set<String>> SUB_TYPES_BY_GROUP = Map.of(
            GROUP_FUND, Set.of(
                    "cash", "wechat", "alipay", "bank_card"
            ),
            GROUP_CREDIT, Set.of(
                    "credit_card", "huabei", "jiebei", "jd_baitiao", "meituan_yuefu",
                    "douyin_yuefu", "wechat_fenfu"
            ),
            GROUP_INVESTMENT, Set.of(
                    "stock", "fund", "gold", "other_wealth"
            )
    );

    private AccountGroupSubTypeCatalog() {}

    public static boolean isValidGroup(String accountGroup) {
        return accountGroup != null && SUB_TYPES_BY_GROUP.containsKey(accountGroup);
    }

    public static boolean isValidSubTypeForGroup(String accountGroup, String subType) {
        if (accountGroup == null || subType == null) {
            return false;
        }
        Set<String> allowed = SUB_TYPES_BY_GROUP.get(accountGroup);
        return allowed != null && allowed.contains(subType);
    }
}
