# Cashew · 金小满 v1.0 双域数据约束表与权限矩阵

> 唯一规格源：[docs/design.md](../design.md) §4、§5、§6.1、§6.5、§7、§8、§9、§10、§13  
> 共享 HTTP 契约：[docs/contracts/openapi.yaml](openapi.yaml)

---

## 1. 双域作用域划分

| 作用域 | 版本计数器表 | 版本字段 | 归属实体 | 可见性与隐私边界 |
|---|---|---|---|---|
| **个人域（User Scope）** | `user_seq_counter(user_id)` | `user_seq` | `account`、`account_adjustment`、`saving_plan`、`recurring_task`、`transaction(scope='user')`（形态 ③ 个人互转 + 形态 ④ 个人归档） | 严格仅限 `user_id` / `owner_user_id` 本人读写，绝不向任何共享账本成员暴露 |
| **账本域（Ledger Scope）** | `ledger_seq_counter(ledger_id)` | `ledger_seq` | `ledger`、`ledger_member`、`ledger_account`、`category`、`transaction(scope='ledger')`（形态 ① 正常账本流水 + 形态 ② 离队冻结历史 + 形态 ⑤ 账本跨用户转账） | 仅当前有效成员可按角色读写；当前绑定到账本的他人账户对同账本成员只读展示真实余额/额度（支持转入/收入/退款，禁止支出/转出/修改）；未绑定或已解绑账户对非创建者脱敏剥离 |

---

## 2. 四种流水记录形态 + 客户端共享脱敏投影（字段可空性与闭合约束表）

数据库 `CHECK` 约束、服务端写前/锁内校验与客户端 drift 校验必须完全闭合以下五种形态：

| 字段 / 规则 | 形态 ① 正常账本流水 | 共享账本客户端脱敏投影（非创建者读形态 ①） | 形态 ② 已退出成员账本冻结历史 | 形态 ③ 个人双账户互转 | 形态 ④ 个人归档流水（离队/删账本转存） |
|---|---|---|---|---|---|
| `scope` | `'ledger'` | `'ledger'` | `'ledger'` | `'user'` | `'user'` |
| `type` | `expense` / `income` / `refund` | `expense` / `income` / `refund` | `expense` / `income` / `refund` | `transfer` | `expense` / `income` / `refund` |
| `ledger_id` | **NOT NULL**（不可变） | **NOT NULL**（不可变） | **NOT NULL**（不可变） | **NULLABLE**（仅本人视图挂靠；离队/删本/清空自动置 `NULL`） | **MUST BE NULL** |
| `author_detached` | `false` | `false` | `true` | `false` | `false` |
| `account_masked`（DTO 投影标记） | `false` | `true`（与形态 ② 严格区分，避免本地 FK 冲突） | `false` | `false` | `false` |
| `account_id` | **NOT NULL**（归属 `created_by` 本人） | **NULL**（服务端脱敏剥离） | **NULL**（离队时清除） | **NOT NULL**（转出账户，归属本人） | **NOT NULL**（归属本人，豁免已归档账户限制） |
| `to_account_id` | **MUST BE NULL** | **MUST BE NULL** | **MUST BE NULL** | **NOT NULL**（转入账户，归属本人且 `≠ account_id`） | **MUST BE NULL** |
| `category_id` | `expense`/`income`: **NOT NULL**（同账本同 `kind`）；`refund`: **MUST BE NULL** | 同形态 ① | 保留原账本内分类引用（`refund` 为 NULL） | **MUST BE NULL** | **MUST BE NULL** |
| `original_transaction_id` | `refund`: **NOT NULL**（同账本未删 `expense`，不可变）；其余 **NULL** | 同形态 ① | 保留原账本内原单引用（`refund` 非空） | **MUST BE NULL** | **MUST BE NULL** |
| `saving_plan_id` | `income`: **NULLABLE**（本人计划）；`expense`/`refund`: **NULL** | **NULL**（服务端脱敏剥离） | **NULL**（离队时清除） | **NULLABLE**（本人计划；绑定账户必须 `= to_account_id`） | `income`: 系统转存时**完整继承**原 `saving_plan_id`（豁免已归档计划限制，禁止用户新增关联）；其余 **NULL** |
| `origin_ledger_id` | **NULL** | **NULL** | **NULL** | **NULL** | **NOT NULL**（来源账本 ID） |
| `origin_transaction_id` | **NULL** | **NULL** | **NULL** | **NULL** | **NOT NULL**（来源流水 ID，用于防重与搜索去重） |
| `detached_ledger_name` | **NULL** | **NULL** | **NULL** | 离队/删本/清空解绑后写入来源账本名快照，挂靠态为 **NULL** | **NOT NULL**（来源账本名快照） |
| `detached_category_name` | **NULL** | **NULL** | **NULL** | **NULL** | **NOT NULL**（含归档退款继承原单分类名快照） |
| `detached_at` | **NULL** | **NULL** | **NULL** | 解绑时可记录或 **NULL** | **NOT NULL** |
| `amount_cent` | `1 .. 99,999,999,999` | `1 .. 99,999,999,999` | `1 .. 99,999,999,999` | `1 .. 99,999,999,999` | `1 .. 99,999,999,999` |
| `type` 可变性 | 不可变（删旧建新） | 只读 | 不可变 | 不可变 | 不可变 |
| 编辑与删除权限 | 仅 `created_by` 本人可改删 | 他人不可改删（可对他人 `expense` 发起退款） | **冻结只读**（重加后仍不可改删） | 仅本人可改删 | **冻结金额/日期/账户/计划归属**（仅可查看或补充 `note`） |
| 计入账户净余额 | 计入 `created_by` 账户余额 | 不计入非创建者余额 | **不计入任何个人账户余额** | 计入转出/转入两端账户余额 | 计入本人账户余额（保障离队/删本零跳变） |
| 计入账本收支 | 是（退款冲减原分类支出） | 是 | 是 | **否**（不计入月/年/全部收支） | 仅在勾选「个人记录」搜索时计入，且与形态 ② 同查自动去重 |

### 2.1 退款与关联实体附加不变量

1. **退款完整性（§5.4）**：
   - 原单必须同账本、未删除、`type = 'expense'`；禁止对 `income` / `transfer` / `refund` 退款。
   - `refund.biz_date >= original.biz_date`；`refund.original_transaction_id` 永久不可修改。
   - 锁内累计未删退款总额 `<= original.amount_cent`；存在任意未删退款的原单禁止删除；原单金额不得降低至已退总额以下；删除部分退款立即恢复可退额度。
   - 修改原单 `category_id` 时，所有关联退款在统计与搜索中的分类归属同步更新。
   - 信用卡本期冲抵仅计「退至该信用卡账户」的退款；退至其他账户仅冲减分类支出。
2. **存钱计划关联（§5.4、§10）**：
   - 仅 `income`（形态 ① 及系统转存继承的形态 ④）与 `transfer`（形态 ③）允许携带 `saving_plan_id`。
   - 用户新增或变更 `saving_plan_id` 时强校验：计划归属本人、`status = 'active'`、`biz_date ∈ [start_date, end_date]`（`end_date` 为 NULL 表示开放）、计划必须已绑定账户，`transfer.to_account_id` 或 `income.account_id` 必须等于 `saving_plan.account_id`。
   - 系统自动离队转存与账本迁移豁免「已归档账户 / 已归档存钱计划禁止新增引用」限制；计划归档后允许修改历史流水备注或取消关联，禁止调整金额。
3. **周期任务失联保护（§5.6）**：
   - 新建及启用态下所有类型（含 `transfer`）均必填有效 `ledger_id`，`expense`/`income` 另必填同账本 `category_id`，`transfer` 的 `category_id` 为空；`txn_template` 严禁 `refund` 或 `saving_plan_id`。
   - 因账本删除/撤权/迁移进入失联暂停态（`enabled = false`）时，允许 `ledger_id = NULL` 且 `txn_template.category_id = NULL`，并写入 `detached_ledger_name` / `detached_category_name` 快照，保障客户端撤权清库后 SQLite `PRAGMA foreign_key_check` 零违规。

---

## 3. PostgreSQL 16 与客户端唯一键与索引约束表

| 表名 | 唯一约束 / 关键约束定义 | PostgreSQL 特性与业务目的 |
|---|---|---|
| `users` | `UNIQUE (lower(email))` | 邮箱规范化小写全局唯一 |
| `ledger_accounts` | `PRIMARY KEY (ledger_id, account_id)` | 账本绑定账户（M:N）；成员仅可绑定/解绑本人活跃账户，`owner` 可解绑任意成员账户；账本内记账/退款/周期任务仅可选本账本绑定账户（支出/转出仅限本人绑定账户，收入/退款/转入可含同账本他人绑定账户） |
| `ledger_members` | `UNIQUE (ledger_id, user_id) WHERE status = 'active'` | 每个存续账本同一用户至多一条有效成员关系；应用层单事务保障恰有 ≥1 位且唯独当前 owner 规则（禁止删除/降级最后一位 owner） |
| `categories` | `UNIQUE NULLS NOT DISTINCT (ledger_id, kind, parent_id, name) WHERE deleted_at IS NULL` | **PG 16 `NULLS NOT DISTINCT`** 确保 `parent_id IS NULL` 的一级分类亦不可重名；名称 trim 规范化；禁止自指/环/三级嵌套；V12 `chk_categories_icon_len` 允许 ≤64 字符内置键/emoji 或 ≤65536 字符 `data:image/(png|jpeg|webp);base64,...` 自定义图标 |
| `accounts` | `UNIQUE (user_id, name) WHERE deleted_at IS NULL` | 同用户未删除账户名唯一（trim 规范化）；有引用（流水/`account_adjustment`/`saving_plan`/`recurring_task`）只能归档不可软删 |
| `saving_plans` | `UNIQUE (user_id, name) WHERE deleted_at IS NULL` | 新建、编辑和恢复必须绑定本人有效账户；同用户未删除计划名唯一（含已归档计划占位，软删后释放）；`target_amount_cent > 0`；`end_date IS NULL OR end_date >= start_date` |
| `transactions`（个人归档防重） | `UNIQUE (owner_user_id, origin_ledger_id, origin_transaction_id) WHERE scope = 'user' AND origin_transaction_id IS NOT NULL` | 保证「离队 → 重加 → 再离队 → 删账本」任意序列下形态 ④ 个人归档唯一不重复、余额与存钱计划进度零跳变 |
| `transactions`（账本 CSV 去重键） | `UNIQUE (ledger_id, import_source_id) WHERE scope = 'ledger' AND import_source_id IS NOT NULL` | 账本域导入去重（含软删行）；与 `effective_key = COALESCE(import_source_id, transaction.id)` 协同防往返翻倍 |
| `transactions`（个人 CSV 去重键） | `UNIQUE (owner_user_id, import_source_id) WHERE scope = 'user' AND import_source_id IS NOT NULL` | 个人域转账 CSV 导入去重（含软删行） |
| `recurring_occurrence_log` | `PRIMARY KEY (recurring_task_id, planned_occurrence)` | 与流水实体 UUID 解耦的永久期次唯一锁：原流水软删、账本迁移重建新 UUID（更新 `current_transaction_id`）、离队归档或并发多实例崩溃均绝不重复生成 |
| `sync_idempotency_user` | `UNIQUE (user_id, sync_epoch, mutation_id)` | 个人域推送幂等键：同键同规范化载荷哈希原样回放、同键异载荷拒绝、回放前重鉴权 |
| `sync_idempotency_ledger` | `UNIQUE (user_id, ledger_id, membership_epoch, sync_epoch, mutation_id)` | 账本域推送幂等键 |
| `online_command_idempotency` | `UNIQUE (user_id, command_id)` | 全部在线命令幂等键：同键同规范化载荷哈希安全回放结果摘要（含退本/删本后回执丢失场景不泄露无权明细） |

---

## 4. 统一写事务锁序与锁内重校验（§6.1）

所有涉及业务写入、对账、周期生成、迁移、清空、离队/删账本与 CSV 导入的服务端写事务必须严格遵循同一锁序与超时约定（`SET LOCAL lock_timeout = '5s'`）：

1. **预读受影响锁集合**：提前解析本次操作涉及的全部 `account_id`（含编辑更换时的旧账户 + 新账户、转账双账户、迁移/离队涉及账户）、`user_id`、`ledger_id`（含迁移双账本 A、B）及原单引用。
2. **严格升序加行锁（`SELECT ... FOR UPDATE`）**：
   - **顺位 ①**：`accounts` 行，按 `account_id ASC`
   - **顺位 ②**：`user_seq_counter` 行，按 `user_id ASC`
   - **顺位 ③**：`ledger_seq_counter` 行，按 `ledger_id ASC`
3. **锁内重校验**：持锁后重查当前用户权限、`auth_epoch`、成员关系、`membership_epoch`/`content_epoch`/`ledger_version`、账户/分类/计划归档状态、累计退款总额、`baseline_account_version` 与完整受影响锁集合。
   - 若持锁后发现需要额外锁定更早顺位的对象（例如并发改动导致旧账户变更），**立即回滚事务并重新预读重锁，严禁逆序补锁**。
4. **单事务提交**：递增对应 `user_seq` / `ledger_seq`（CSV 批量按 `seq + N` 版本段预留）、递增受影响账户 `account_balance_version`、写入业务实体与幂等结果表，一次提交。

---

## 5. 双域角色与权限矩阵（§7.1）

| 能力 | 个人域本人 | 账本 `member` | 账本 `owner` | 备注 |
|---|---|---|---|---|
| 账户/对账调整/存钱计划/周期记账/个人互转/个人归档 | ✅ 仅本人 | — | — | 绝对私密，他人零可见 |
| 查看账本全部流水（他人账户脱敏）与统计报表 | — | ✅ | ✅ | 非创建者收 `account_masked = true` |
| 新增账本流水；编辑/删除**自己创建的**未冻结流水 | — | ✅ | ✅ | 严禁他人修改/删除创建者流水 |
| 对**他人**支出原单发起退款（退款入本人账户） | — | ✅ | ✅ | 遵守原单退款额与日期保护 |
| 隐藏 / 恢复显示账本（`ledger_member.hidden_at`） | — | ✅ | ✅ | 个人视图偏好，不影响他人与余额 |
| 主动退出账本 | — | ✅ | ❌（最后一位 owner 禁退，须先转让或删除） | 单事务触发个人域自动转存 |
| 导出所属账本 CSV（他人私有账户与存钱计划脱敏置空） | — | ✅ | ✅ | 均导出全量未删流水 |
| 管理账本分类（增改排/归档/软删）、修改账本设置（名/封面/类型） | — | ❌ | ✅ | 改类型不覆盖已有分类 |
| 管理成员（生成/撤销账本邀请码、移除成员、转让 owner） | — | ❌ | ✅ | 转让 owner 单事务完成 |
| 批量 CSV 导入到账本 | — | ❌ | ✅ | 单文件 ≤ 5000 行，单事务提交 |
| 迁移账本（A → B） | — | ❌ | ✅（须同时为 A、B owner 且 `A ≠ B`） | 禁止迁移含他人有效流水的共享账本 |
| 清除账单 | — | ❌ | ✅ | 禁止清空含他人有效流水的共享账本 |
| 删除账本 | — | ❌ | ✅ | 单事务独立扫描全员三类记录（含零流水成员） |

---

## 6. 在线命令前置版本条件矩阵（5 类分级 · §6.5）

| 类别 | 包含在线命令 | 对应端点 | 必须携带与锁内校验的前置条件 |
|---|---|---|---|
| **第 1 类：创建账本** | 创建账本 | `POST /api/v1/ledgers` | `instance_id`、`sync_epoch`、`command_id` |
| **第 2 类：邀请码加入账本** | 邀请码加入账本 | `POST /api/v1/ledgers/join` | 有效账本 `invite_code`、`sync_epoch`、`command_id` |
| **第 3 类：普通账本管理** | 改名/封面/类型、隐藏/取消隐藏、绑定/解绑账本账户、生成/撤销账本邀请码、移除成员、主动退出、转让 owner | `PATCH /api/v1/ledgers/{ledger_id}`、`POST .../hide`、`POST .../accounts`、`POST .../accounts/{account_id}/unbind`、`POST .../invites`、`POST .../invites/{invite_id}/revoke`、`POST .../members/{target_user_id}/remove`、`POST .../leave`、`POST .../transfer-ownership` | `command_id`、`sync_epoch`、`membership_epoch`、`expected_ledger_version` |
| **第 4 类：清除账单 / 删除账本** | 清除账本全部流水、删除账本 | `POST /api/v1/ledgers/{ledger_id}/clear-transactions`、`POST /api/v1/ledgers/{ledger_id}/delete` | `command_id`、`sync_epoch`、`membership_epoch`、预览确认时的 `expected_ledger_version` 与 `content_epoch` |
| **第 5 类：迁移账本（A → B）** | 原子迁移源账本 A 全部流水至目标账本 B | `POST /api/v1/ledgers/{ledger_id}/migrate` | `command_id`、`sync_epoch`、源账本 A 与目标账本 B 各自的 `(membership_epoch, expected_ledger_version, content_epoch)` |

> **补充约束**：所有有持久副作用的在线命令均按 `(user_id, command_id)` 记录规范化载荷哈希与结果摘要。若退出或删除成功但回执丢失，同 `command_id` 同载荷重放直接返回「已成功」摘要且绝不回传已无权访问的账本对象明细；同 `command_id` 异载荷返回 `409 IDEMPOTENCY_PAYLOAD_MISMATCH`。
