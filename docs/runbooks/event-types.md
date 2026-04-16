# Runbook · 事件类型

**权威定义：** agent-bus 内部事件模型、各类型的 schema、合成规则。

## 统一事件结构

所有事件归一化为以下 schema：

```json
{
  "event_id": "evt_01J9...",              // ULID 或 sys-<timestamp>
  "ts": "2026-04-16T15:04:00Z",           // ISO 8601 UTC
  "type": "minutes.ready",                 // 枚举值见下
  "source": "feishu",                      // feishu | git | scheduler | bus
  "project": "demo-ecommerce",             // 项目 slug；部分事件可为 null
  "payload": { /* 类型相关 */ }
}
```

## 事件类型一览

| type | source | 触发 | 关键 payload 字段 |
|------|--------|------|-------------------|
| `im.message` | feishu | 人给 bot 发消息 / 群里 @ bot | bot, sender, text, chat_id |
| `minutes.ready` | feishu | 妙记转写完成 | minutes_id, title, participants, transcript_path |
| `file.changed` | git | 仓库有新 commit | commit, author, changed_paths[] |
| `task.state_changed` | bus | frontmatter state 变化 | task_id, from, to |
| `task.clarification_needed` | bus | 新增 `## ⚠️ 【回问 X】` 块 | task_id, target_agent, question |
| `task.clarification_resolved` | bus | 回问块下出现 `### 回答` 小节 | task_id, target_agent, answer |
| `task.rework_requested` | bus / feishu | 人类 bot 打回 / QA 发现缺陷 | task_id, target_agent, reason |
| `task.approval_granted` | bus | approvals 门从 pending → approved | task_id, gate, approver |
| `task.approval_rejected` | bus | approvals 门从 pending → rejected | task_id, gate, rejector, reason |
| `task.conflict_detected` | bus (pm-agent 内部合成) | 新需求与已有 PRD 冲突 | task_id, conflict_diff |
| `cron.tick` | scheduler | 定时器触发 | schedule, tag |
| `cron.adhoc` | bus | 突发触发（死信堆积等） | reason |

## 各类型的详细 schema + 样例

### 1. `im.message`

```json
{
  "event_id": "evt_01J9ABC",
  "ts": "2026-04-16T10:15:00Z",
  "type": "im.message",
  "source": "feishu",
  "project": null,
  "payload": {
    "bot": "pm_bot_alice",
    "sender": { "id": "ou_alice", "name": "Alice" },
    "chat_id": "oc_direct_alice",
    "chat_type": "p2p",
    "text": "客户说要加个导出 excel 的功能",
    "mentions": [],
    "msg_id": "om_msg_12345"
  }
}
```

**合成方式：** 飞书 IM webhook 直接转换。bot 字段映射通过 `people/*.md` 的 bot 字段查表。

### 2. `minutes.ready`

```json
{
  "event_id": "evt_01J9DEF",
  "ts": "2026-04-16T15:04:00Z",
  "type": "minutes.ready",
  "source": "feishu",
  "project": "demo-ecommerce",
  "payload": {
    "minutes_id": "min_xyz789",
    "title": "需求评审 2026-04-16",
    "duration_seconds": 3600,
    "participants": ["alice", "bob", "carol", "dan"],
    "transcript_path": "projects/demo-ecommerce/meetings/2026-04-16-需求评审.md"
  }
}
```

**合成方式：**
1. 飞书推 `vc.meeting.meeting_ended_v1` webhook
2. bus 轮询 `minutes.list` 至妙记就绪（最多 30 分钟）
3. 调 `GET /minutes/v1/minutes/{id}/transcript` 拉转写
4. 识别项目归属：标题关键字匹配 + 参会人交集最大的项目（必须 ≥2 人属于同项目）
5. 生成 md 文件 → `git commit`
6. 发事件

### 3. `file.changed`

```json
{
  "event_id": "evt_01J9GHI",
  "ts": "2026-04-16T15:36:15Z",
  "type": "file.changed",
  "source": "git",
  "project": "demo-ecommerce",
  "payload": {
    "commit": "abc123def",
    "author": "dev-agent-bob",
    "message": "feat: implement /oauth/login endpoint",
    "changed_paths": [
      "projects/demo-ecommerce/tasks/T-001.md",
      "projects/demo-ecommerce/tasks/T-001/DEV.md"
    ]
  }
}
```

**合成方式：** git post-receive hook 发给 bus；bus 按 commit diff 识别变更路径并归类到项目。

### 4. `task.state_changed`（bus 合成）

```json
{
  "event_id": "evt_01J9JKL",
  "ts": "2026-04-16T15:36:30Z",
  "type": "task.state_changed",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-001",
    "from": "dev-in-progress",
    "to": "ready-for-qa",
    "triggered_by": "dev-agent-bob",
    "suggest_next_state_in_commit": "abc123def",
    "owner_human": "bob"
  }
}
```

**合成方式（伪代码级）：**
```
for each path in file.changed.payload.changed_paths:
    if path matches "projects/*/tasks/T-*.md":
        parse frontmatter of old (git show HEAD~1:<path>) and new (git show HEAD:<path>)
        if old.state != new.state:
            emit task.state_changed(task_id, from=old.state, to=new.state)
```

### 5. `task.clarification_needed`

```json
{
  "event_id": "evt_01J9MNO",
  "ts": "2026-04-16T15:21:00Z",
  "type": "task.clarification_needed",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-001",
    "target_agent": "pm-agent",
    "target_agent_id": "pm-agent-alice",
    "raised_by": "dev-agent-bob",
    "raised_in_file": "projects/demo-ecommerce/tasks/T-001/DEV.md",
    "question": "PRD 第 2.3 节没说错误码策略——沿用 401 还是新增？",
    "context": "- 其他接口统一用 401\n- OAuth 规范建议 invalid_grant 用 400"
  }
}
```

**合成方式：**
```
for each path in file.changed.payload.changed_paths:
    if new file contains "## ⚠️ 【回问 <X>-agent】" block not in old:
        parse block → extract ### 问题 and ### 上下文 / 已知
        resolve target_agent_id from project: find agent with role=<X> assigned to this project
        emit task.clarification_needed
```

### 6. `task.clarification_resolved`

```json
{
  "event_id": "evt_01J9PQR",
  "ts": "2026-04-16T15:35:30Z",
  "type": "task.clarification_resolved",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-001",
    "target_agent": "dev-agent",
    "target_agent_id": "dev-agent-bob",
    "resolved_by": "pm-agent-alice",
    "answer": "沿用 401"
  }
}
```

**合成方式：** 同上，但检测 `### 回答` 小节新增。

### 7. `task.rework_requested`

```json
{
  "event_id": "evt_01J9STU",
  "ts": "2026-04-16T17:10:00Z",
  "type": "task.rework_requested",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-001",
    "target_agent_id": "dev-agent-bob",
    "requested_by": "alice",
    "reason": "需求描述不完整，验收标准缺少边界场景"
  }
}
```

**触发源：** 人类在 bot 说"打回 T-001 理由 XX"（通过 approval-gates.md 的指令解析） 或 QA 写 state=blocked 且 blocked_by 指向 dev。

### 8. `task.approval_granted` / `task.approval_rejected`

```json
{
  "event_id": "evt_01J9VWX",
  "ts": "2026-04-16T17:10:10Z",
  "type": "task.approval_granted",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-001",
    "gate": "prod_deploy",
    "approver": "dan",
    "approved_at": "2026-04-16T17:10:10Z"
  }
}
```

**合成方式：** approvals 表的 decision 从 pending → approved/rejected 时。

### 9. `task.conflict_detected`

**触发源：** pm-agent 在做冲突检测时，发现新需求与已有 PRD 有矛盾，主动向 bus 报。

```json
{
  "event_id": "evt_01J9YZA",
  "ts": "2026-04-16T15:10:00Z",
  "type": "task.conflict_detected",
  "source": "bus",
  "project": "demo-ecommerce",
  "payload": {
    "task_id": "T-042",
    "conflict_with_version": "0.1",
    "new_version": "0.2",
    "diff_path": "tasks/T-042/PRD.md",
    "summary": "支持范围从 Excel 扩展到 CSV + Excel"
  }
}
```

### 10. `cron.tick`

```json
{
  "event_id": "sys-2026-04-16T09:00:00Z",
  "ts": "2026-04-16T09:00:00Z",
  "type": "cron.tick",
  "source": "scheduler",
  "project": null,
  "payload": {
    "schedule": "0 9 * * 1-5",
    "tag": "daily"
  }
}
```

### 11. `cron.adhoc`

```json
{
  "event_id": "sys-2026-04-16T16:15:23Z",
  "ts": "2026-04-16T16:15:23Z",
  "type": "cron.adhoc",
  "source": "bus",
  "project": null,
  "payload": {
    "reason": "dead_letter_spike",
    "threshold": 5,
    "current_count": 7
  }
}
```

## 事件合成的幂等要求

bus 对每个原始输入（webhook、commit、cron）必须保证：
- 同一个原始输入 → 同一个合成事件 event_id（确定性生成）
- 同一个 event_id 最多一条 `executions` 记录进入 succeeded 状态

实现方式：event_id 由以下字段哈希（当类型与负载的"同一性"成立时）：
- `im.message`: feishu msg_id
- `minutes.ready`: minutes_id
- `file.changed`: commit hash
- `task.*`: commit hash + 事件类型 + 相关 task_id（同一个 commit 可能触发多个任务事件）
- `cron.tick`: schedule + bucketed_ts（按分钟取整）

## 修改此文档的同步清单

- [ ] 若新增事件类型，更新 `.agent-bus/subscriptions.yaml.example` 中订阅示例
- [ ] 若修改 payload 字段，更新订阅 YAML 里的 JMESPath 表达式
- [ ] 同步更新 `.agent-bus/schema.sql` 的 events 表注释
- [ ] 通知所有 agent 的 CLAUDE.md 若订阅了该类型则更新处理逻辑
