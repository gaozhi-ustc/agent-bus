---
name: 状态机协议
description: 任务 state 字段的合法值、合法流转、suggest_next_state 语义
type: reference
---

**权威位置：** `docs/contracts/state-machine.md`（DOT 图、15 场景、审批门触发）。

## 执行者快速参考

### 9 个状态 + 3 终态

`draft → requirement-review → ready-for-dev → dev-in-progress → ready-for-qa → qa-in-progress → ready-for-deploy → deployed`

任意点可进 `blocked`（可恢复）、`rejected` / `cancelled`（终态）。

### 我不能做的事

- 直接修改 `tasks/T-*.md` 的 frontmatter `state` 字段
- 跨级流转（如 `dev-in-progress` 直接跳 `ready-for-deploy`）

### 我应该做的事

在我产出的执行记录块里写：
```
suggest_next_state: ready-for-qa
```

bus 会：
1. 解析 commit 里的 suggest
2. 检查流转合法性（dev-in-progress → ready-for-qa 是合法的）
3. 检查前置条件（artifacts.dev 非空）
4. 通过 → 写 state 字段 + 发 task.state_changed 事件
5. 不通过 → 不改 state、audit_log 记录、bot 卡片反馈

### 进 blocked 的必要条件

若我 suggest `blocked`，必须在同一次 commit 里：
- 写明 blocked_by 字段（在 frontmatter 追加）
- 在 md 正文里说明"什么解除后可恢复"
