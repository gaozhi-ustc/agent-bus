---
name: 仓库编码规范索引
description: 代码风格、目录约定、分支策略、CI 要求的权威位置
type: reference
---

**权威文档位置：** `docs/CONVENTIONS.md`（该文件由首个实施 PR 创建；若当前不存在，代表本原型阶段未产出业务代码仓库——那么本 memory 只能作为"未来补齐"的提示）。

## 快速参考（兜底，直到 docs/CONVENTIONS.md 存在）

### 分支策略

```
main                           # 生产分支；受保护，禁止直推
  ← feature branch (feat/T-<id>-<slug>)
  ← fix branch     (fix/T-<id>-<slug>)
  ← chore branch   (chore/<slug>)    # 不关联具体任务
```

- 每个 PR 最多关联一个任务
- PR 合并后分支立即删除（远端 + 本地）
- 严禁 force push 到 main；feature 分支可以 force push（但 PR review 中尽量 amend 而非新 commit）

### 文件布局（若将来有业务代码）

```
<repo-root>/
├── cmd/                       # Go 入口程序
├── internal/                  # Go 内部包（不对外导出）
├── pkg/                       # 可被外部使用的库
├── scripts/                   # 运维脚本
├── tests/                     # 集成测试、E2E
├── Makefile                   # 标准目标：test / lint / typecheck / build
└── go.mod / requirements.txt / package.json
```

### 命名与风格

- Go：`gofmt` + `golangci-lint run` 必须通过
- Python：`black` 格式化 + `ruff` linter
- 测试文件命名：`*_test.go` / `test_*.py`
- 敏感字段永不入日志（密码、token、身份证号）；统一 mask：`<string>.Mask()` 返回前后几位 + `*`

### CI 要求（`.github/workflows/ci.yml` 或等效）

- PR 打开时自动跑：lint → typecheck → test → build
- 任一 step 失败，PR 不可合
- 本地必须能跑通（与 CI 同样的 Makefile 目标）

### 提交信息（独立于 commit-message contract）

- 内容遵循 `docs/contracts/commit-message.md`（agent-bus 强制前缀）
- 人类开发者的 commit 也遵循同样格式（`[event=manual] [task=<id>] [agent=human-<name>]`）

## 修改此文档

- docs/CONVENTIONS.md 变更时，本 memory 的"快速参考"段也更新
- 但 DO NOT 把规范细节完全复制到此处——保持"指路"性质

## 历史决策（运行时累积）

（示例格式）
- 2026-04-XX：选择 Go 1.22 + Python 3.12；Why: 项目基础设施统一
- 2026-04-XX：禁用 os.Getenv，统一用 config struct；Why: 避免隐式依赖，方便测试
