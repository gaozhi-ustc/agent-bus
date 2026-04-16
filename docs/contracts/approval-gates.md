# 契约 · 审批门禁

**权威定义：** policies.yaml 里 gates 的 schema、与 md 的合流规则、bot 指令解析。

## 门（gate）的 schema

`.agent-bus/policies.yaml` 中 `gates.<gate-name>` 的结构：

```yaml
gates:
  <gate-name>:
    required_before_state: <目标状态>    # string, enum from state-machine
    approver: <approver-kind>             # enum: owner_human | project_owner | specific_user
    approver_value: <可选>                # 当 approver=specific_user 时必填，写员工 id
    timeout_hours: <int>                  # 等待上限；到时如何处理见下
    timeout_action: <escalate | wait>    # escalate: reporter 日报置顶；wait: 继续等（默认）
    description: <string>                 # 人类可读的解释
```

## 原型默认门

```yaml
gates:
  requirement:
    required_before_state: ready-for-dev
    approver: owner_human
    timeout_hours: 72
    timeout_action: escalate
    description: "需求评审门：PM 员工须确认 PRD 准确后方可进开发"

  prod_deploy:
    required_before_state: deployed
    approver: project_owner
    timeout_hours: 24
    timeout_action: escalate
    description: "生产部署门：项目负责人须显式批准才能上线"
```

## approvals 字段（md 侧）与 approvals 表（SQLite 侧）的合流

bus 做决策时**同时看两处**：

1. **md 侧**：`tasks/T-NNN.md` 的 `approvals.<gate>` 字段
2. **SQLite 侧**：`approvals` 表中 `(task_id=T-NNN, gate=<gate>)` 的记录

### 合流规则

| md 值 | SQLite 记录 | bus 裁决 |
|-------|-------------|---------|
| `pending` | 无 | 门未通过 |
| `pending` | `decision=approved` | **以 md 为准 → 未通过**；bus 补发通知"你上次在 bot 的批准未落盘到 md" |
| `approved-by-X@T` | `decision=approved, decided_by=X, decided_at=T` | 通过 |
| `approved-by-X@T` | 无 | **以 md 为准 → 通过**；bus 补一条表记录 |
| `approved-by-X@T1` | `decision=approved, decided_at=T2 (T2>T1)` | **以 md 为准 → 通过**（忽略表里的更新时间戳） |
| `rejected-by-X@T` | 任何 | 拒绝；任务流转到 `rejected`；md 正文必须含"驳回理由"段 |

**md 是权威源**。表只是索引 / 性能优化。不一致时 bus 输出 audit_log 并以 md 为准。

## 审批人解析

- `approver: owner_human` → 任务 frontmatter 的 `owner_human` 字段
- `approver: project_owner` → `projects/<project>/README.md` 的 frontmatter `owner` 字段
- `approver: specific_user` → `approver_value` 直接字面量

只有审批人**本人**（通过自己的 bot 账号）说"批准/驳回 T-NNN" 时才有效。其他人说无效，bus 忽略并发卡片给说话人："你不是此任务的审批人，请转告 <X>"。

## Bot 指令解析（人类 → 审批）

接收通道：任何员工的 bot 收到 IM 消息。bot worker 解析下列模式：

### 批准

| 模式（中文正则） | 等效英文 | 效果 |
|----------------|---------|------|
| `^(我)?批准\s*(T-\d+)(\s+(上线\|prod\|部署))?$` | `approve T-001`、`approve T-001 prod` | 若含"上线/prod"则是 `prod_deploy` 门，否则是 `requirement` 门 |
| `^(同意\|通过)\s*(T-\d+)$` | `ok T-001` | 同上（默认 requirement 门） |
| `^确认\s*(T-\d+)\s*(上线\|prod)$` | `confirm T-001 deploy` | `prod_deploy` 门 |

### 驳回

| 模式 | 效果 |
|------|------|
| `^(驳回\|打回)\s*(T-\d+)[，,]?\s*(理由\|原因)[是为:：]?\s*(.+)$` | 记 rejected-by-<user>；reason 存 md 的"驳回理由"段和 approvals 表 |

### 其他

| 模式 | 效果 |
|------|------|
| `^(T-\d+)\s*状态\??$` | 回报任务当前状态（查询，不改） |
| `^(取消\|不做了)\s*(T-\d+)$` | state=cancelled（仅 owner_human 或 project_owner 可做） |
| `^(打回\|重做)\s*(T-\d+)$` | 仅用于 requirement-review → draft；无 reason 时 bot 反问 |

## 审批流的执行顺序

```
1. agent suggest_next_state
2. bus 检查目标状态是否在某 gate 的 required_before_state 列表里
3. 若否 → 直接写 state（如果其他校验通过）
4. 若是 → 做合流检查：
   a. 读 md 的 approvals.<gate>
   b. 读 approvals 表
   c. 按合流规则裁决
5. 若通过 → 写 state + 同步表（若 md 走在前面）；发卡片给 owner
6. 若未通过 → state 不动；发卡片给审批人请求批准
```

## 超时处理

- `timeout_action: wait`：bus 什么都不做，继续等
- `timeout_action: escalate`：
  - bus 给 reporter-agent 发 signal "T-NNN 在 <gate> 超 <hours>h 未决"
  - reporter 在下一次日报置顶此任务
  - 不自动改 state

## 修改此契约的同步清单

- [ ] `agents/_shared/memory/protocol_approval_gates.md`
- [ ] `.agent-bus/policies.yaml.example`
- [ ] `.agent-bus/schema.sql`（approvals 表）
- [ ] `docs/contracts/state-machine.md`（哪些流转有门）
- [ ] `docs/contracts/frontmatter.md`（approvals 字段格式）
