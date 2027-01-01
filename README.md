<p align="center">
  <img src="docs/assets/logo.png" alt="金小满 Logo" width="128" height="128" />
</p>

<h1 align="center">金小满</h1>

<p align="center">
  本地优先、开源自部署的个人与家庭记账应用
</p>

<p align="center">
  <em>一点一点，小得盈满。</em>
</p>

---

## 品牌故事

一颗腰果，生来就带着温柔的弧度——像弯月，也像轻轻合拢、接住生活烟火的手心。

**金小满**把两颗金色的腰果相对环抱，外沿拼成一枚圆融的**古铜钱**，内弧之间恰好围出一枚清朗的**方孔**：

- **一颗腰果，叫「日常」**：记下清晨的咖啡、周末的晚餐和每一笔真实的收支流动。
- **另一颗腰果，叫「守护」**：托住存钱目标与周期账单，也陪伴家庭成员在同一本账本里协作记录，彼此透明又各自保留隐私边界。
- **外圆内方，小得盈满**：外圆是生活的温度与圆满，内方是资产的分寸与秩序。不必追求暴富，每月盈余一点，心愿接近一点，便是「金小满」。

---

## 核心功能

- **账单首页与日期维度**：支持「按月 / 按年 / 全部」切换，电光蓝汇总卡展示结余、收入与支出，按日分组展示流水明细与小计。
- **记一笔与计算器键盘**：支持「支出 / 收入 / 转账」与退款；内置一级分类网格与内联二级分类气泡、支持 `+ / −` 运算的计算器键盘、「再记」连录、分钟级业务时间（固定业务时区 `Asia/Shanghai`）。
- **多账本与多人协作**：
  - 首次注册自动创建初始「日常账本」，并支持新建、修改、隐藏、迁移、清空与删除账本。
  - 通过账本邀请码邀请成员加入同一账本，支持转让创建者、移除成员与主动退出。
  - **严格隐私脱敏**：其他成员查看共享流水时，私有账户名、余额与存钱计划自动脱敏为「他人账户」；挂靠共享账本的个人转账对其他成员完全不可见。
  - **创建者权限保护**：共享账本内仅流水创建者本人可修改或删除自己的记录；成员仍可对他人的支出发起退款并退入本人账户。
  - **离队与删账本零跳变**：成员退出、被移除或账本被删除时，服务端单事务自动将私有流水转存个人归档、解绑个人转账并暂停关联周期任务，余额与存钱计划进度零跳变。
- **资产与信用卡管理**：
  - 支持「资金」与「信用卡」两类账户分组、内置银行与支付平台图标、隐私金额遮罩与归档折叠区。
  - 信用卡支持账单日/还款日配置、今日免息最长免息卡提醒、首期已出账/未出账分拆及基于 `account_balance_version` 的目标余额对账调整。
- **存钱计划**：归属个人域，**必须绑定本人有效未归档账户**；顶部按单计划目标封顶计算总体进度，支持「+ 存入一笔」、达标徽章与归档管理。
- **周期记账（服务端唯一生成）**：支持每日 / 每周 / 每月 / 每年重复规则（**执行日期最多 28 号**，避免部分月份缺失 29/30/31 日）；**所有类型（含周期转账）均须绑定归属账本**；通过 `recurring_occurrence_log` 永久防重，支持自动暂停与原因提示。
- **本地优先与自动同步**：
  - 双域同步模型：个人域（`user_seq`）与账本域（`ledger_seq`）隔离同步，依赖顺序推送 + `sync_round_id` 一致快照分页 + 单 SQLite 事务原子提交。
  - 登录或恢复会话、回到前台及本地产生变更后自动触发同步（800ms 防抖合并），前台定时拉取远端增量；支持冲突双版本对比与「同步待处理」队列裁决。
- **搜索筛选、统计报表与 CSV**：多维筛选（时间、多账本含个人记录、多资产、收支两级分类、金额区间、账单类型与关键词）；本地分类统计与近 6 月收支趋势；标准 14 列 CSV 预检、原子导入与脱敏导出。
- **外观与安全**：浅色 / 深色（WCAG 2.2 AA）/ 跟随系统主题；登录前配置自部署服务器地址与测试连接；管理员可在「账号与安全」生成与撤销注册邀请码。

---

## 技术栈

| 层 | 技术选型 |
| --- | --- |
| 客户端（`/app`） | Flutter `3.50.3` / Dart `3.14.3`、`drift 2.36.0` + SQLite、`Inter` 等宽数字 |
| 服务端（`/server`） | Spring Boot `4.1.4`、Java `21`、Maven Wrapper |
| 数据库 | PostgreSQL `16` + Flyway 数据库迁移 |
| 共享契约（`/docs`） | OpenAPI (`docs/contracts/openapi.yaml`) + 双端一致约束与 fixtures |

---

## 快速开始

### 1. Docker Compose 自部署服务端

Compose 默认使用预构建镜像 `ghcr.io/isharechat/cashew-server:v1.1.0-beta.1`，支持 Linux `amd64` 和 `arm64`。私有镜像需先用有仓库访问权限的 GitHub 账号和具备 `read:packages` 权限的个人访问令牌执行 `docker login ghcr.io`。

在项目根目录准备环境变量并启动 `postgres` 与 `cashew-server`：

```bash
export CASHEW_JWT_SECRET=$(openssl rand -hex 48)
export POSTGRES_PASSWORD=$(openssl rand -hex 18)
export CASHEW_BOOTSTRAP_ADMIN_EMAIL=admin@example.com
export CASHEW_BOOTSTRAP_ADMIN_PASSWORD='YourStrongPassword!'
export CASHEW_BOOTSTRAP_ADMIN_NICKNAME='管理员'
# 如需允许无邀请码自助注册，设为 true（默认 false）
export CASHEW_OPEN_REGISTRATION=false

docker compose pull
docker compose up -d
```

升级前先验证数据库备份能恢复。跨越 V14 或 V15 时安排维护窗口，先在与生产规模相近的备份副本上计时。V14 校验约束并创建索引，V15 增加清理索引，期间可能阻塞写入。通过 `CASHEW_SERVER_IMAGE` 设置目标版本并执行 `docker compose pull`，停止所有连接该库的服务端实例和写入任务（单机执行 `docker compose stop server`）。保留 PostgreSQL 运行，只启动一个新版实例 `docker compose up -d server`。确认 Flyway 迁移成功、健康检查通过后，再启动其他实例并恢复流量。迁移失败时保持停写，检查日志和备份，避免直接修改已应用的迁移。如需从源码构建，执行 `docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build`。

[Server Image](.github/workflows/server-image.yml) 会在推送版本标签时构建并发布同标签的镜像。已推送的标签也可以在 Actions 页面手动运行该工作流。

验证服务健康状态：

```bash
curl http://127.0.0.1:8080/api/v1/meta
```

> 服务端默认监听 `127.0.0.1:8080`；如需对公网或局域网提供访问，请配置反向代理（HTTPS）并合理设置 `CASHEW_BIND_HOST` 与 `CASHEW_PORT`；反代层建议剥离外部伪造的 `Forwarded` 头。首次初始化管理员完成后，建议从环境配置中移除 `CASHEW_BOOTSTRAP_ADMIN_PASSWORD`。

#### 备份恢复与代次轮换

从历史数据库备份恢复后、对外恢复服务前，**必须**单事务执行 [scripts/rotate-epochs-after-restore.sql](scripts/rotate-epochs-after-restore.sql) 轮换 `sync_epoch` 与 `auth_epoch` 并全量撤销旧 `refresh_token`，使旧设备安全隔离未发草稿并在重新登录后重建一致快照：

停止所有服务端实例。在覆盖原库前查询 `SELECT GREATEST(sync_epoch, auth_epoch) FROM app_meta WHERE singleton_id = 1`，将结果与库外保存的历次恢复记录取最大值，设置为 `PREVIOUS_EPOCH`。恢复备份后执行下列命令。

```bash
docker compose exec -T postgres psql -X -U "${POSTGRES_USER:-cashew}" -d "${POSTGRES_DB:-cashew}" \
  -v ON_ERROR_STOP=1 -v previous_epoch="${PREVIOUS_EPOCH:?请提供历史最大代次}" < scripts/rotate-epochs-after-restore.sql
```

确认输出的两个代次均高于历史最大值，将新值按 `instance_id` 保存在备份之外，再启动服务。原库不可用时可从库外记录读取上限。若记录也丢失，需先确认新代次高于所有历史值，单靠系统时间无法排除时钟回拨导致的重复。

### 2. 运行客户端

在 `/app` 目录下构建或启动 Flutter 客户端：

```bash
cd app
flutter pub get

# 构建 Android Debug 包
flutter build apk --debug

# 或直接运行到已连接的模拟器 / 真机
flutter run
```

首次打开应用时，点击底部「**服务器设置**」填写自部署服务地址并点击「测试连接」：

- **Android 模拟器**访问宿主机 `8080` 端口：`http://10.0.2.2:8080`
- **iOS 模拟器 / 真机**（局域网）：`http://<宿主机IP>:8080` 或你的 HTTPS 域名

### 3. 发布 Android 更新

推送 `v1.0.1` 或 `v1.0.1-beta.1` 格式的标签会触发 [Android Release](.github/workflows/android-release.yml)，使用同一把发布密钥构建并校验 APK，将 `cashew-android.apk` 和 `updates.json` 上传到 GitHub Release。`-beta.N` 标签发布为预发布。已推送但尚未发布的标签可在 Actions 页面手动运行该工作流。

自动发布需要仓库 Secrets `ANDROID_RELEASE_KEYSTORE_BASE64` 和 `ANDROID_RELEASE_KEYSTORE_PASSWORD`。密钥库使用 PKCS12 格式，别名为 `cashew`，密钥使用相同密码。每次发布前在 `app/pubspec.yaml` 更新版本和构建号，显示版本须与标签一致，同渠道构建号递增。可通过仓库 Variables `CASHEW_BETA_MANIFEST_URL` 和 `CASHEW_STABLE_MANIFEST_URL` 设置应用内检查更新使用的 HTTPS 地址，指向工作流自动维护的固定清单地址，例如 `https://github.com/OWNER/REPO/releases/download/manifest-beta/updates.json`；每次发布后工作流会把 `updates.json` 覆盖上传到对应的 `manifest-beta` / `manifest-stable` 预发布。清单地址在打包时写入 App，未配置时「版本与更新」显示「当前渠道未配置更新」。私有 GitHub Release 需要登录下载，App 的更新清单地址应可直接访问。

#### 手动构建与验收

首次预发布使用 Git 标签 `v1.0.0-beta.1`、发行渠道 `beta`，安装包版本为 `1.0.0+2`。为 Beta 包设置 `CASHEW_UPDATE_CHANNEL=beta`，并把更新清单放在随 Beta 发布持续更新的 HTTPS 地址。GitHub 的 `releases/latest` 不包含预发布版本。

1. 在 `app/pubspec.yaml` 更新版本和构建号。同一平台、同一渠道的构建号必须递增。
2. 用同一份发布密钥签署历次 APK。在 `app/android/key.properties` 设置 `storeFile`（绝对路径或相对 `app/android`）、`storePassword`、`keyAlias`、`keyPassword`。签名文件由维护者保管。
3. 执行下面的命令。第一个地址指向 GitHub Release 中的稳定更新清单，第二个地址指向本次发布页。可传上次发布的本地清单作为第三个参数，以校验 Android 构建号并保留 iOS 等其他条目。

```bash
export ANDROID_BUILD_TOOLS="$ANDROID_HOME/build-tools/36.0.0"
bash app/tool/build_android_release.sh \
  https://github.com/OWNER/REPO/releases/latest/download/updates.json \
  https://github.com/OWNER/REPO/releases/tag/v1.0.1
```

4. 从 `app/build/cashew-release/` 取出 `cashew-android.apk` 和 `updates.json`，一起上传到同一个 GitHub Release 草稿，验收后发布。iOS 沿用现有安装方式，有可安装构建时才在同渠道加入 `ios` 条目。没有发布源的包仍显示当前版本。fork 可在打包时指定 `CASHEW_UPDATE_MANIFEST_URL` 和 `CASHEW_UPDATE_CHANNEL`（默认 `stable`）。

发布前在保有本地账本和待同步记录的设备上验证同签名覆盖安装，再验证「新 App + 旧服务端」与「旧 App + 新服务端」。对于签名不同的旧安装，先在旧 App 完成同步并处理冲突草稿，再切换安装。用测试服务器提高最低版本，验证 App 收到 `426` 后可离线记账，恢复兼容后原队列能续传。自部署实例通过 `CASHEW_MINIMUM_CLIENT_VERSION` 设置联机门槛，所有受影响平台都有可安装更新后才提高该值。

---

## 开发与测试

```bash
# 客户端静态检查与测试
cd app
dart analyze lib test
flutter test --no-pub

# 服务端集成测试（需要本机 Docker，基于真实 PostgreSQL 16 Testcontainers）
cd server
./mvnw test

# 双设备与生命周期实连 E2E（指定测试服务地址）
cd app
CASHEW_LIVE_SERVER_URL=http://127.0.0.1:8080 \
CASHEW_LIFECYCLE_TEST_URL=http://127.0.0.1:8080 \
flutter test --no-pub test/core/sync/dual_device_live_milestone_test.dart \
  test/core/sync/ledger_lifecycle_live_test.dart \
  test/core/sync/v1_p0_domains_live_e2e_test.dart
```

---

## 目录结构

```text
.
├── app/                # Flutter 客户端（iOS / Android）
│   ├── assets/         # 应用图标、银行图标、封面与 Inter 字体
│   ├── lib/core/       # 契约、领域引擎、Drift 存储、网络与同步引擎、公共组件
│   └── lib/features/   # 认证、账单、搜索、记一笔、资产、存钱计划、账本、统计、我的
├── server/             # Spring Boot 服务端与 Flyway SQL 迁移
├── docs/               # 设计规格、OpenAPI 契约与品牌资源
│   ├── assets/logo.png # 金小满应用 Logo
│   ├── design.md       # 唯一产品与技术设计规格
│   └── contracts/      # OpenAPI、双域约束与同步状态机
├── CODING_STANDARDS.md # 编码、视觉还原与测试规范
└── docker-compose.yml  # 一键自部署编排文件
```

---

## 相关文档

- 设计规格（唯一契约）：[docs/design.md](docs/design.md)
- 编码与视觉规范：[CODING_STANDARDS.md](CODING_STANDARDS.md)
- HTTP 契约：[docs/contracts/openapi.yaml](docs/contracts/openapi.yaml)
- 双域数据约束：[docs/contracts/dual-domain-constraints.md](docs/contracts/dual-domain-constraints.md)
- 同步状态机：[docs/contracts/sync-state-machine.md](docs/contracts/sync-state-machine.md)
