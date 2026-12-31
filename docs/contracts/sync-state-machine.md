# Cashew · 金小满 v1.0 双域同步与状态转换表

> 唯一规格源：[docs/design.md](../design.md) §2、§6、§7.3、§8.2、§14  
> 共享 HTTP 契约：[docs/contracts/openapi.yaml](openapi.yaml)  
> 并发与冲突基准样例：[docs/contracts/fixtures/sync-concurrency-fixtures.json](fixtures/sync-concurrency-fixtures.json)

---

## 1. 单轮同步总状态机（Handshake → Dependency Push → Consistent Round Pull → Single-Tx Commit）

| 当前状态 | 触发事件 | 校验条件与动作 | 下一状态 | 不变量与禁止行为 |
|---|---|---|---|---|
| `IDLE` | 启动联网同步（手动/前景唤醒/操作后） | 检查存在有效会话与本地 `instance_id` | `HANDSHAKING` | 未登录或无 `instance_id` 禁止进入同步 |
| `HANDSHAKING` | `POST /api/v1/sync/handshake` 返回 `200` | 校验 `instance_id` 一致、协议版本兼容；比对 `sync_epoch` 及各账本 `(membership_epoch, content_epoch)` 与 `revoked_ledger_ids` | 若 `sync_epoch` 变更 → `EPOCH_RESET_STAGING`；否则先隔离已撤权/旧代次账本草稿 → `PUSHING` | `instance_id` 不一致直接中止并提示切换实例；`401 AUTH_EPOCH_MISMATCH` 立即隔离本地未发草稿并跳转重新登录 |
| `HANDSHAKING` | 返回 `401`（过期/`auth_epoch` 轮换） | 先尝试一次 `/api/v1/auth/refresh`；若 refresh 亦 `401`（改密/备份恢复全量撤销） | `AUTH_REQUIRED_DRAFT_SAFE` | 严禁静默清空本地未发草稿；须安全保留隔离待重登重建后复核 |
| `PUSHING` | 取出可执行的 Outbox 批次（≤ 100 条，满足 `depends_on` 拓扑就绪） | `POST /api/v1/sync/push` 逐项执行；同批次按回执分类处理 | 若仍有未冲突且依赖满足项 → 继续 `PUSHING`；否则 → `OPENING_ROUND` | **推送回执里的 `assigned_seq` 绝不推进任何拉取游标**；单条冲突/拒绝立即出队隔离，不阻塞无关记录 |
| `OPENING_ROUND` | 推送阶段结束 | `POST /api/v1/sync/rounds` 在服务端**单一 PostgreSQL 一致性视图**冻结 `sync_round_id`、个人域 `user_high_watermark`、各账本 `(ledger_seq, membership_epoch, content_epoch, ledger_version)`、`account_balance_versions` 与有界有效期 `expires_at` | `PULLING_SNAPSHOT` | 严禁混用不同时间点拉取的跨账本切片 |
| `PULLING_SNAPSHOT` | 顺序/分页拉取 `pull/user` 与全部有效账本 `pull/ledger`（每页 ≤ 500 条） | 每页签发并校验有界快照票据 `(snapshot_id, sync_round_id, scope, sync_epoch, membership_epoch, content_epoch, high_watermark, next_page_token, expires_at)`；服务端每页重鉴权与重验代次；所有增量与暂存冲突版本写入 staging 暂存区 | 全部作用域 `has_more = false` → `VALIDATING_STAGING` | 未完成全量分页前绝不修改正式业务表或向 UI 发布中间余额 |
| `PULLING_SNAPSHOT` | 任一作用域返回 `410 SNAPSHOT_EXPIRED` / `409 SYNC_ROUND_INCONSISTENT` / `403`（分页中途被移出） | 丢弃本轮全部 staging 暂存（若 403 则先标记该账本待清理） | `HANDSHAKING`（重开整轮） | 绝不拼接新旧两轮的不同视图切片 |
| `VALIDATING_STAGING` | 校验跨作用域依赖完整性 | 若存在跨快照依赖缺失且 `latest_seq > high_watermark` | 若重试轮次 `< 3 轮` → 丢弃暂存并回到 `OPENING_ROUND` 补拉；若 `>= 3 轮` → 丢弃暂存并重建全量快照 | 严格封顶 **3 轮** 追赶，防止活锁 |
| `VALIDATING_STAGING` | 依赖闭合且与暂存冲突版本（如引用新账户 B）外键完全满足 | 进入单一 drift SQLite 事务 | `COMMITTING_ATOMIC` | 所有校验必须在提交前完成 |
| `COMMITTING_ATOMIC` | 在**同一个本地 drift SQLite 事务**内落库 | 原子写入：个人域增量 + 各账本域增量 + `account_balance_versions` + 暂存服务端冲突版本覆写 + 离队个人归档 + 撤权账本清理 + 全部游标推进（不入 Outbox） | `IDLE`（事务提交后统一通知 UI 刷新余额/账单/报表） | 拉取/回执/回滚永不写入 Outbox（杜绝循环推送）；任意阶段进程强杀后重启由 SQLite 事务原子回滚，零 0 元/2 倍余额撕裂 |

---

## 2. 实体依赖 Outbox 状态转换表（§6.3）

| Outbox 状态 | 触发事件 | 动作 | 下一状态 | 说明 |
|---|---|---|---|---|
| `PENDING` | 本地业务写（新建/编辑/归档/删除） | 与本地业务表在同一 drift 事务写入，显式记录 `depends_on`（同实体前序 + 跨实体强依赖，如 `account_create -> txn_create -> account_archive`）与规范化载荷哈希 | `PENDING` | 个人域引用账本的操作（挂靠 `ledger_id` 的 `transfer` 或 `recurring_task`）同步快照目标账本 `(membership_epoch, content_epoch)` |
| `PENDING` | 同一未推送记录再次离线编辑 | 在本地合并入现有 `PENDING` 项（保持原创建/编辑语义与依赖边并集） | `PENDING` | 减少冗余推送；已进入 `IN_FLIGHT` 的项不可覆盖，后续编辑新建子项并 `depends_on` 该 `IN_FLIGHT` 项 |
| `PENDING` | 调度器选中（全部 `depends_on` 已 `ACKED`） | 标记 `IN_FLIGHT` 并随 `POST /api/v1/sync/push` 发送（每批 ≤ 100 条） | `IN_FLIGHT` | 依赖未就绪的项不得提前越序发送 |
| `IN_FLIGHT` | 收到 `accepted` 或 `idempotent_replay` | 标记完成并移除队列；回填本地实体 `last_seq` 与依赖链中下一条未发项的新 `base_seq` | `ACKED`（清理） | **绝不推进 pull 游标**；若回执网络丢失，下次以相同 `mutation_id` 重发，服务端凭幂等键原样返回不增版本 |
| `IN_FLIGHT` | 收到可重试错误（网络超时、`LOCK_TIMEOUT`、`SERVICE_UNAVAILABLE`、`retryable=true`） | 保持原 `mutation_id`，递增重试计数与退避时间 | `PENDING`（`RETRY_BACKOFF`） | 用户可在「同步待处理 → 网络失败」查看或手动触发立即重试 |
| `IN_FLIGHT` | 收到不可重试冲突或拒绝（`BASE_SEQ_CONFLICT`、`TOMBSTONE_CONFLICT`、业务约束拒绝、权限/代次变化、`retryable=false`） | **立即移出可执行 Outbox**，转入持久化冲突草稿表；仅将强依赖该项的下游子项置 `BLOCKED_BY_PARENT` | `ISOLATED_IN_CONFLICT` | 同一账本或个人域内所有无依赖记录继续正常推送，绝不整队卡死 |
| `BLOCKED_BY_PARENT` | 父项在待处理页裁决重建/另存成功 | 自动将子项中的父实体引用重绑定为新父 ID 并恢复可执行 | `PENDING` | 保障离线「建户 A → 用 A 支出」在父项修正重建后可无缝续推 |
| `BLOCKED_BY_PARENT` | 父项在待处理页被用户放弃 | 级联放弃或转入独立待处理提示 | `DISCARDED` | 永不向服务端发送必然孤儿化的子项 |

---

## 3. 冲突裁决与离线新建撤销状态转换表（§6.4、§6.7、§8.2）

| 冲突场景 | 触发条件 / 错误码 | 客户端即时本地状态处理 | 待处理分类 | 允许的用户裁决路径 | 禁止操作 |
|---|---|---|---|---|---|
| **普通编辑版本冲突** | `BASE_SEQ_CONFLICT`（推送或拉取覆盖未发修改） | 持久化冲突草稿并出队。若 `server_record` 引用本地尚不存在的跨域实体（如另一设备新建账户 B），**禁止直接写入本地业务表**，先暂存待本轮 `sync_round_id` 一致快照统一原子落库 | 业务冲突 | ① **保留服务端**：删除草稿，零入队；② **保留本地**：生成**新 `mutation_id`** + 携带服务端最新 **`base_seq`** 重新入队 | 禁止复用旧 `mutation_id` 重发（会触发 `IDEMPOTENCY_PAYLOAD_MISMATCH`）；禁止绕过快照破坏外键 |
| **撞服务端墓碑** | `TOMBSTONE_CONFLICT`（`server_deleted = true`） | 持久化草稿并随快照落库墓碑 | 业务冲突 | ① **放弃修改**；② **另存为新记录**（生成新 UUID + 新 `mutation_id`，清理原草稿） | 禁止「保留本地并覆盖原 ID」（墓碑不可复活） |
| **离线新建遭业务约束拒绝** | `operation = create` 返回 `rejected`（如双端并发退款超额 `REFUND_AMOUNT_EXCEEDS_ORIGINAL`、重名、日期早于期初） | **在同一本地 drift 事务内撤销乐观写入记录**（从正式业务表移除并回滚余额/报表展示），草稿连同 `error_code` 移入冲突表 | 业务冲突 | ① 修改草稿后以**新 `mutation_id`** 重发（重绑定挂起子项）；② 放弃（级联放弃依赖子项） | 禁止保留幽灵失败记录污染本地余额或报表 |
| **已存在记录业务约束冲突** | `operation = update/delete` 返回业务约束拒绝（如原单已有退款禁止删除） | 本地覆写回服务端有效版本，草稿连同 `error_code` 移入冲突表 | 业务冲突 | 编辑修正后以新 `mutation_id` + 新 `base_seq` 重发，或放弃 | 禁止强行覆盖 |
| **对账调整基线过期** | `ACCOUNT_BALANCE_VERSION_MISMATCH`（或本地同步/冲突前置校验拦截） | 作废本次对账目标草稿并提示重新同步核对 | 业务冲突（不可强推） | 仅可同步完成后基于最新 `B(effective_date)` 与最新 `account_balance_version` 重新发起对账 | **严禁**提供「保留本地差额强行提交」 |
| **权限或代次变化** | `AUTH_FORBIDDEN`、`MEMBERSHIP_EPOCH_MISMATCH`、`CONTENT_EPOCH_MISMATCH`、`SYNC_EPOCH_MISMATCH` | 立即停止对应作用域推送；隔离旧代次草稿；不泄露无权对象明细 | 权限或代次变化 | ① 重建快照后查看/清理草稿；② 有权前提下经新代次手动另存或放弃 | 禁止自动将旧 `membership_epoch` / `content_epoch` / `sync_epoch` 草稿静默重发到新代次或已清空账本 |
| **网络或暂时性锁冲突** | 网络断开、`LOCK_TIMEOUT`、`SERVICE_UNAVAILABLE` | 保留原 `mutation_id`，自动指数退避重试 | 网络失败 | 联网自动重试 / 手动重试 / 放弃草稿 | 禁止因暂时性失败丢弃本地草稿 |

---

## 4. 撤权清库、代次切换与备份恢复状态转换表（§6.6、§7.3）

| 触发事件 | 服务端原子动作 | 客户端状态转换与本地动作 |
|---|---|---|
| **成员被移除 / 主动退出共享账本** | 单事务（统一锁序）独立扫描 3 类记录：① 失效 `ledger_member` 并增 `ledger_version`；② 将该成员未转存私有流水（含关联存钱计划 `income` 继承 `saving_plan_id`、对他人退款带原分类名快照）转存个人域形态 ④（受 `(owner_user_id, origin_ledger_id, origin_transaction_id)` 唯一防重）；③ 解绑该成员挂靠该账本的个人 `transfer` 并暂停指向该账本的 `recurring_task`（清 `ledger_id` & `category_id` 写名称快照，`paused_reason = 'ledger_revoked'`）；④ 原账本流水置形态 ②（`author_detached = true`, 清 `account_id`/`saving_plan_id`） | 握手发现 `revoked_ledger_ids`（或分页中 403）→ 停推该账本、隔离未发草稿 → 在同一 `sync_round_id` 拉取个人域形态 ④ 归档与解绑结果 → **同一 drift 事务内落库个人域归档 + 清理已撤权账本本地数据与游标**，全程 `foreign_key_check` 零违规、余额零跳变 |
| **账本被 Owner 删除** | 单事务独立扫描**全部成员**（含零账本流水成员）的三类记录：私有流水转存各自个人域形态 ④、挂靠转账解绑、周期任务置暂停（`paused_reason = 'ledger_deleted'`）并清空外键引用；软删账本并失效全部成员 | 同上，单 drift 事务完成归档入库与本地账本清库 |
| **成员退出后重新加入（`membership_epoch` 换新）** | 授予全新 `membership_epoch` | 隔离旧 `membership_epoch` 草稿（绝不自动提交）→ 清旧账本游标 → 从一致快照拉取新代次数据 → 形态 ② 只读保留、形态 ④ 唯一防重、搜索联查自动去重 |
| **清除账单 / 迁移账本（`content_epoch` 递增）** | 递增源账本 `content_epoch` 与 `ledger_version`（迁移同步更新目标账本 `ledger_version` 与 `recurring_occurrence_log`） | 拦截所有带旧 `content_epoch` 的账本草稿及个人域挂靠任务/转账写入 → 经单一 `sync_round_id` 一致视图同步双账本与个人域 → 单 drift 事务原子提交，杜绝 0 元/2 倍余额中间态 |
| **服务端从旧备份恢复** | 运维必须同时执行：① 轮换 `sync_epoch`；② 轮换 `auth_epoch`（或 JWT 签名密钥）并全量撤销全部旧 `refresh_token`；③ 管理员复核已恢复邀请码与成员列表 | ① 未过期旧 access token 与旧 refresh token 均立即返回 `401 AUTH_EPOCH_MISMATCH` / `AUTH_REFRESH_REVOKED`；② 客户端安全保留并隔离未发草稿，引导重新登录；③ 重新登录后因 `sync_epoch` 变化强制清库并从一致快照重建本地数据，最后引导用户在「同步待处理」复核本地草稿 |
| **客户端退出登录 / 切换服务器** | `POST /api/v1/auth/logout` 撤销当前设备 `refresh_token` | 退出前提醒处理未发草稿；确认退出后清理本地令牌、当前会话数据与隔离副本；返回登录前服务器配置页重新经 `/api/v1/meta` 校验 `instance_id` 后方可登录新服 |
