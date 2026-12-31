# Cashew · 金小满 v1.0 锁定工具链版本矩阵与升级治理

> 规格基线：[docs/design.md](../design.md) §2、§14、§16 · 工程规范：[CODING_STANDARDS.md](../../CODING_STANDARDS.md) §3

---

## 1. 锁定工具链版本矩阵

| 层级 / 组件 | 锁定版本 | 本机验证路径 / 固定策略 | 关键约束与漂移防护 |
|---|---|---|---|
| **后端运行时（JDK）** | **OpenJDK 21**（本机实测 `21.0.11`） | `JAVA_HOME=/opt/homebrew/opt/openjdk@21`<br>`PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH"` | 本机默认 Homebrew `mvn` 可能指向 JDK 26；所有构建、测试与 CI 脚本**必须显式导出 `JAVA_HOME=/opt/homebrew/opt/openjdk@21`**，且 `pom.xml` 锁定 `<java.version>21</java.version>` 与 `maven-enforcer-plugin` 校验 Java 21 |
| **后端构建工具** | **Maven 3.9.16 + Maven Wrapper (`./mvnw`)** | 服务端工程根提交 `/server/mvnw`、`/server/.mvn/wrapper/maven-wrapper.properties` | 所有服务端构建统一使用 `./mvnw` 包装器，消除本机全局 Maven 版本漂移 |
| **后端框架** | **Spring Boot 4.1.4** | `/server/pom.xml` 父 POM 精确锁定 `4.1.4` | 覆盖 Spring Security JWT（含持久化 `auth_epoch` 校验）、Spring Web、JDBC/JPA、定时调度 |
| **生产与测试数据库** | **PostgreSQL 16** | `postgres:16`（Docker Compose 与 Testcontainers 均锁定 16 主版） | 必须为 PG 16 以原生支持 `UNIQUE NULLS NOT DISTINCT`（一级分类唯一性）、一致快照与行锁超时 `lock_timeout = 5s` |
| **数据库迁移** | **Flyway (`spring-boot-starter-flyway` + `flyway-database-postgresql`)** | `/server/pom.xml` 显式引入 PG 模块，由 Spring Boot 4.1.4 BOM 管理版本 | 测试必须同时覆盖空库全新迁移与增量升级迁移，严禁跳过 Flyway 改用自动建表 |
| **后端容器化测试** | **Testcontainers 2.x (`testcontainers-postgresql`)** | 由 Spring Boot 4.1.4 BOM 统一管理 `2.x` 坐标 | 禁止使用 H2 内存库替代 PostgreSQL 16；并发锁序、唯一索引、事务回滚均跑真实 PG 16 容器 |
| **容器运行时** | **Docker Engine 29.7.2 + Docker Compose v2** | `docker compose` 两容器架构（`server + postgres`，数据库端口不对外暴露） | 负责真实联调环境、健康检查（`depends_on` + `healthcheck`）与 §17 运维备份演练 |
| **客户端 SDK（Flutter / Dart）** | **Flutter 3.50.3 / Dart 3.14.3** | 固定绝对路径 `/Users/kyle/development/flutter/bin/flutter` 与 `/Users/kyle/development/flutter/bin/dart` | **严禁使用 Homebrew PATH 中的其他 Flutter（如 3.50.1）**，防止 Dart analyzer、代码生成与 Golden 像素渲染漂移 |
| **客户端本地数据库** | **drift 2.36.0**（+ 对应匹配版 `drift_dev` / `sqlite3_flutter_libs`） | `/app/pubspec.yaml` 锁定 `drift: 2.36.0`，`pubspec.lock` 提交入库 | 常规领域测试可用内存 drift，同步持久化、强杀恢复、分页中断、撤权清库与 `PRAGMA foreign_key_check` **必须运行真实临时文件 SQLite** |
| **共享契约与校验** | **OpenAPI 3.1.0 + Python 3 stdlib / Ruby Psych** | `python3 docs/contracts/verify_contracts.py -v` | 零脆弱外部 pip/npm 依赖；前后端契约测试共同消费 `docs/contracts/openapi.yaml` 与 `docs/contracts/fixtures/` |

---

## 2. 标准执行命令锁定模板

### 2.1 服务端（`/server`）

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21
export PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH"
java -version   # 必须输出 openjdk version "21.x"
./mvnw verify
```

### 2.2 客户端（`/app`）

```bash
export FLUTTER_BIN=/Users/kyle/development/flutter/bin/flutter
export DART_BIN=/Users/kyle/development/flutter/bin/dart
"$FLUTTER_BIN" --version   # 必须输出 Flutter 3.50.3 / Dart 3.14.3
"$FLUTTER_BIN" analyze
"$FLUTTER_BIN" test
```

### 2.3 共享契约自检（仓库根 / 工作树根）

```bash
python3 docs/contracts/verify_contracts.py -v
```

---

## 3. 版本升级责任与变更流程

1. **禁止隐式漂移**：任何业务工单（票 02–24）不得在未更新本矩阵文档的情况下擅自升级主/次版本（如 Spring Boot、JDK、PostgreSQL、Flutter、drift）。
2. **升级触发与审批责任**：
   - **补丁级安全修复**（如 JDK `21.0.x`、Spring Boot `4.1.x` 安全补丁）：由触发该升级的后端/运维工单责任人提交独立变更说明，并在真实 PG 16 Testcontainers 与 Compose 环境下重跑全量后端集成测试 + 契约校验。
   - **客户端 SDK / drift 升级**：由客户端架构负责人或对应 UI 回归工单执行，必须同步更新本矩阵、重新执行全量 `flutter analyze` + 真实文件 SQLite 迁移测试 + **全部 29 节点 Golden 人工核验**（严禁盲目 `--update-goldens` 掩盖视觉差异）。
   - **数据库主版本或协议破坏性变更**：必须同步提升 `/api/v1/meta` 的 `protocol_version` 与 `minimum_client_version`，补充 Flyway 迁移与向后兼容策略，并更新 `docs/contracts/openapi.yaml` 与 `docs/contracts/fixtures/`。
