---
name: 测试与质量命令清单
description: 本地与 CI 必跑的命令、期望输出、失败的处理路径
type: reference
---

## 命令清单

| 目标 | 命令 | 期望输出（摘要） | 失败怎么办 |
|------|------|-----------------|----------|
| 单元测试 | `make test` | `PASS` / 覆盖率 ≥ 70% | 本节"失败处理" |
| Lint | `make lint` | 无 warning 更无 error | 按报错修；若某条规则确有必要违反，用 `//nolint:<rule>` 注释并说明 |
| 类型检查 | `make typecheck` | `no issues found` | 补类型注解；不用 `any` / `interface{}` 泛用 |
| 构建 | `make build` | 生成 `dist/` 下的二进制 | 修复构建错误 |
| 集成测试 | `make integration-test` | `PASS` | 可能需本地起 docker 依赖（见 docker-compose.test.yml） |
| E2E | `make e2e` | `PASS`（耗时 5-10 分钟） | 仅在 PR 合并前 final 跑；本地开发不必每次 |
| 负载测试 | `make load-test` | 输出 p50/p95/p99 latency | 仅在性能敏感 PR 前跑 |

> **说明：** 上述命令基于"未来仓库将有 Makefile"的约定；当前原型阶段 Makefile 尚未产出。具体 target 实现待业务代码首个 commit 建立。

## 失败处理路径

### 单测挂了
1. 读完整输出（不是只看第一行）
2. 判断：是我新改的代码导致？还是预先存在的问题？
3. 若是我的问题 → 修 → 再跑；不要提交"跳过"
4. 若是预存问题（在某 branch 或 main 都挂） → 在 DEV.md 标注 + 回问（是接受 skip 还是先修现有 bug）

### Lint 挂了
- 多数可 `gofmt -w` / `black` 自动修
- 规则问题（如"函数过长"）→ 改代码结构，不要加 nolint

### 集成测试挂了
- 先确认 docker 依赖已起（`docker-compose -f docker-compose.test.yml up -d`）
- 若外部依赖（飞书 API）在测试环境不可达 → 该测试应使用 test double；若项目还没提供 double，在 DEV.md 提 TODO 并回问 QA

### 覆盖率不够
- 核心业务路径没覆盖 → **必须补测试再交付**
- 边缘路径（如 panic handler）覆盖不足 → 可以接受，在 DEV.md 说明

## 运行时记录

（每次发现测试挂了但你无法 5 分钟内修好时，追加一条，含：任务 ID、失败命令、根因、解决路径）

- （示例格式）
- （示例）T-042 · `make integration-test` 挂：因为 staging 库 schema 未同步。解决：补了迁移文件 `migrations/005.sql`。
