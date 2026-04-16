# 契约 · commit 消息格式

**权威定义：** agent、bus、人类（通过 bot 代签）的所有 git commit 必须遵守此格式。审计依赖它。

## 强制结构

```
<scope-prefix> <type>: <summary>

<optional body>
```

### scope-prefix（必填）

格式：`[event=<evt_ULID>] [task=<T-NNN>] [agent=<agent-id>]`

- `<evt_ULID>`：触发本次 commit 的事件 ID；若是系统同步（如妙记自动落盘）用 `sys-<timestamp>`
- `<T-NNN>`：关联任务 id；若跨多任务用 `multi` 或最主要任务
- `<agent-id>`：执行者 id；若是 bus 自己 commit（状态流转、board.md 更新）用 `bus`

示例：
```
[event=evt_01J9...ABC] [task=T-001] [agent=dev-agent-bob]
```

### type（必填）

- `feat`：新增内容（新任务、新文档）
- `fix`：修复已有内容
- `docs`：只改 docs/ 或 agent CLAUDE/memory
- `chore`：元数据变动（board.md 更新、audit log 归档）
- `sync`：系统同步（妙记落盘、飞书 webhook 数据镜像）
- `revert`：回退（必须附 `Reverts: <sha>` 字段）

### summary（必填）

- imperative 式（"add / fix / update"，不是 "added / fixed"）
- ≤ 60 字符
- 不以句号结尾

### body（可选）

空行后，多行描述。字段用 `Key: value` 格式；常用字段：

- `Reverts: <sha>`（revert 必含）
- `Co-Authored-By: <human>`（bot 代签人类指令时）
- `Breaking-Change: <描述>`（API 破坏性变更）
- `suggest_next_state: <state>`（agent 希望 bus 流转到某状态；bus 识别后执行）

## 完整样例

### 样例 1：dev agent 完成开发

```
[event=evt_01J9ABCDEF] [task=T-001] [agent=dev-agent-bob] feat: implement /oauth/login endpoint

Files:
- src/auth/oauth.go (new)
- tasks/T-001/DEV.md (updated)

suggest_next_state: ready-for-qa
```

### 样例 2：bus 流转状态

```
[event=evt_01J9GHIJKL] [task=T-001] [agent=bus] chore: transition T-001 state dev-in-progress → ready-for-qa

Triggered by: dev-agent-bob suggestion in commit abc123
Preconditions verified: artifacts.dev non-null
```

### 样例 3：妙记同步

```
[event=sys-2026-04-16T15:04Z] [task=multi] [agent=bus] sync: minutes 2026-04-16-需求评审

Source: feishu minutes id=min_xyz
Project: demo-ecommerce
```

### 样例 4：人类通过 bot 审批

```
[event=evt_01J9MNOPQR] [task=T-001] [agent=pm-agent-alice] docs: record requirement approval for T-001

approvals.requirement: approved-by-alice@2026-04-16T11:02:00Z
Co-Authored-By: alice <alice@example.com>
```

### 样例 5：revert

```
[event=evt_01J9STUVWX] [task=T-001] [agent=bus] revert: rollback state change on T-001

Reverts: def456
Reason: approval门 未实际通过，bus 误合流
```

## 反例（禁止）

### 反例 1：缺前缀

```
feat: add oauth login
```
→ 审计无法关联事件/任务/执行者。**禁止**。

### 反例 2：summary 过长

```
[event=...] [task=...] [agent=...] feat: implement /oauth/login endpoint with full error handling, unit tests, and integration with existing JWT middleware including refresh token support
```
→ 超过 60 字符。拆分：主 summary 短，细节进 body。

### 反例 3：中英混杂无意义

```
[event=...] [task=...] [agent=...] update: 更新了一下东西
```
→ summary 必须能说清"改了什么"。

### 反例 4：多任务未用 multi

```
[event=...] [task=T-001,T-002] [agent=...] ...
```
→ `<T-NNN>` 位置不允许逗号。多任务统一写 `[task=multi]`，细节进 body。

### 反例 5：非 ASCII 前缀字段

```
[事件=...] [任务=...] [智能体=...] ...
```
→ 前缀键名必须英文；value 可以是中文描述（但 ULID 不是）。

## 工具辅助

agent 的 `_shared/CLAUDE.md` 会在"启动时注入"阶段提供 `{{EVENT_ID}}`、`{{TASK_ID}}`、`{{AGENT_ID}}` 环境变量。agent 只需填 `<summary>` 和可选 body。

## 修改此契约的同步清单

- [ ] `agents/_shared/memory/protocol_commit_message.md`
- [ ] `agents/_shared/CLAUDE.md`（commit 前自检 checklist）
- [ ] 审计系统的解析器（落到 `audit_log` 表的正则）
