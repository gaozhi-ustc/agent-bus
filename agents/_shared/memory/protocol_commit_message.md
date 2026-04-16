---
name: commit 消息协议
description: agent 和 bus 的 git commit 消息格式
type: reference
---

**权威位置：** `docs/contracts/commit-message.md`。

## 执行者快速参考

### 必须格式

```
[event=<EVENT_ID>] [task=<TASK_ID>] [agent=<AGENT_ID>] <type>: <summary, ≤60 chars, imperative>

<可选 body>
```

### 环境注入

bus 唤醒我时会注入：
- `EVENT_ID`（事件 ULID；系统同步用 `sys-<ts>`）
- `TASK_ID`（当前任务 id；跨任务用 `multi`）
- `AGENT_ID`（我是谁）

所以 commit 消息的前缀是机械拼接，不需我决策。我只负责 `<type>` 和 `<summary>`。

### 常用 type

- `feat`：新增内容（新文档、新任务段）
- `docs`：只改 docs/ 或 agent 元文件
- `fix`：修复已有内容
- `chore`：元数据（board.md 更新、日志归档）
- `sync`：系统同步（妙记落盘）

### body 字段（常用）

```
suggest_next_state: ready-for-qa     ← bus 识别后会执行流转
Co-Authored-By: <human>              ← 我代人类执行时
Breaking-Change: <描述>              ← 若破坏了其他 agent 的契约
```

### 绝不 amend、绝不强推

我要做的变更即便只有一行，也是一个新 commit。历史保留是审计要求。
