package com.cashew.ledger;

import java.util.List;

/**
 * Built-in two-level preset category templates seeded when creating ledgers.
 */
public final class LedgerPresetCategories {

    public record CategorySeed(String kind, String name, String icon, List<ChildSeed> children) {
    }

    public record ChildSeed(String name, String icon) {
    }

    public static final String INITIAL_LEDGER_NAME = "日常账本";
    public static final String INITIAL_LEDGER_TYPE = "daily";
    public static final String INITIAL_LEDGER_COVER_KEY = "cover_electric_blue";

    private static final List<CategorySeed> DAILY_PRESETS = List.of(
            // Expense roots & level-2 children
            new CategorySeed("expense", "餐饮", "food_dining", List.of(
                    new ChildSeed("堂食", "food_dine_in"),
                    new ChildSeed("外卖", "food_delivery"),
                    new ChildSeed("咖啡", "food_coffee"),
                    new ChildSeed("零食", "food_snacks")
            )),
            new CategorySeed("expense", "交通", "transport", List.of(
                    new ChildSeed("公交地铁", "transport_metro"),
                    new ChildSeed("打车", "transport_taxi"),
                    new ChildSeed("加油停车", "transport_car")
            )),
            new CategorySeed("expense", "购物", "shopping", List.of(
                    new ChildSeed("日用", "shopping_daily"),
                    new ChildSeed("服饰", "shopping_clothing"),
                    new ChildSeed("数码", "shopping_digital")
            )),
            new CategorySeed("expense", "住房", "housing", List.of(
                    new ChildSeed("房租", "housing_rent"),
                    new ChildSeed("水电燃气", "housing_utilities"),
                    new ChildSeed("物业", "housing_property")
            )),
            new CategorySeed("expense", "娱乐", "entertainment", List.of(
                    new ChildSeed("影音", "entertainment_media"),
                    new ChildSeed("运动", "entertainment_sports"),
                    new ChildSeed("聚会", "entertainment_party")
            )),
            new CategorySeed("expense", "医疗", "medical", List.of(
                    new ChildSeed("挂号看病", "medical_clinic"),
                    new ChildSeed("药品", "medical_pharmacy")
            )),
            new CategorySeed("expense", "通讯", "communication", List.of(
                    new ChildSeed("话费", "communication_phone"),
                    new ChildSeed("宽带", "communication_broadband")
            )),
            new CategorySeed("expense", "其它支出", "other_expense", List.of()),
            // Income roots & level-2 children
            new CategorySeed("income", "工资", "salary", List.of(
                    new ChildSeed("月薪", "salary_monthly"),
                    new ChildSeed("奖金", "salary_bonus")
            )),
            new CategorySeed("income", "理财", "investment", List.of(
                    new ChildSeed("利息", "investment_interest"),
                    new ChildSeed("基金股票", "investment_equity")
            )),
            new CategorySeed("income", "兼职", "part_time", List.of()),
            new CategorySeed("income", "红包", "red_packet", List.of()),
            new CategorySeed("income", "其它收入", "other_income", List.of())
    );

    private LedgerPresetCategories() {
    }

    public static List<CategorySeed> presetsFor(String ledgerType) {
        return switch (ledgerType) {
            case "daily" -> DAILY_PRESETS;
            case "travel" -> List.of(
                    root("expense", "交通", "transport", "机票", "火车", "市内交通"),
                    root("expense", "住宿", "housing", "酒店", "民宿"),
                    root("expense", "游玩", "entertainment", "门票", "体验"),
                    root("expense", "餐饮", "food_dining", "正餐", "小吃"),
                    root("income", "旅行收入", "other_income", "分摊收款", "补贴"));
            case "side_hustle" -> List.of(
                    root("expense", "经营成本", "shopping", "材料", "设备", "运费"),
                    root("income", "副业收入", "part_time", "销售", "服务费"));
            case "family" -> List.of(
                    root("expense", "家庭日用", "shopping_daily", "食品", "日用品"),
                    root("expense", "住房", "housing", "房租", "水电燃气"),
                    root("expense", "育儿", "entertainment", "教育", "托育"),
                    root("income", "家庭收入", "salary", "工资", "奖金", "红包"));
            case "custom" -> List.of(root("expense", "支出", "other_expense", "其它支出"),
                    root("income", "收入", "other_income", "其它收入"));
            default -> throw new IllegalArgumentException("Unsupported ledger type");
        };
    }

    private static CategorySeed root(String kind, String name, String icon, String... children) {
        return new CategorySeed(kind, name, icon,
                java.util.Arrays.stream(children).map(child -> new ChildSeed(child, icon)).toList());
    }
}
