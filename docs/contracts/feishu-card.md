# 契约 · 飞书消息卡片

**权威定义：** agent 经 bot 推送给人类的卡片 JSON 结构、分类、行动按钮映射。

## 基础 JSON 骨架

飞书消息卡片（Interactive Card）：

```json
{
  "msg_type": "interactive",
  "card": {
    "config": {
      "wide_screen_mode": true,
      "enable_forward": true
    },
    "header": {
      "title": {
        "tag": "plain_text",
        "content": "<任务 ID> · <当前状态>"
      },
      "template": "<color>"
    },
    "elements": [
      { "tag": "markdown", "content": "<摘要正文 markdown>" },
      { "tag": "action", "actions": [ /* 按钮 */ ] },
      { "tag": "hr" },
      { "tag": "note", "elements": [
        { "tag": "plain_text", "content": "<元信息：event_id / agent / ts>" }
      ]}
    ]
  }
}
```

`header.template` 颜色约定：

| 值 | 场景 |
|----|------|
| `blue` | 信息通知、审阅请求 |
| `green` | 成功、已上线 |
| `orange` | 待审批 |
| `red` | 告警、死信、测试挂 |
| `grey` | 日/周报 |

## 五类卡片

### 类别 1：审阅卡片（PM 给员工看需求草稿）

**触发**：pm-agent 完成需求提取/结构化后。

```json
{
  "header": { "title": { "content": "T-043 · requirement-review · 审阅请求" }, "template": "blue" },
  "elements": [
    { "tag": "markdown", "content": "**从会议《需求评审 2026-04-16》中识别出 3 项变更，请审阅：**\n- **新增** T-043 客户导出功能（A 客户）\n- **新增** T-044 支付超时提示\n- **补充** T-030 新增「双因素」范围" },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "全部批准" }, "value": { "action": "approve_all", "tasks": ["T-043","T-044","T-030"] }, "type": "primary" },
      { "tag": "button", "text": { "content": "逐条处理" }, "value": { "action": "review_individually" } },
      { "tag": "button", "text": { "content": "查看完整 PRD" }, "url": "https://git.example.com/projects/demo-ecommerce/tasks/T-043/PRD.md", "type": "default" }
    ]},
    { "tag": "note", "elements": [{ "tag": "plain_text", "content": "event=evt_01J9... · pm-agent-alice · 2026-04-16T15:04:00Z" }]}
  ]
}
```

**字段映射：**
- `content` 摘要来自 `tasks/T-*.md` 的 `## 摘要` 段前 150 字
- URL 来自 Git web 根 + `artifacts.prd` 字段

### 类别 2：审批卡片（要人批准某个 gate）

```json
{
  "header": { "title": { "content": "T-001 · ready-for-deploy · 待生产审批" }, "template": "orange" },
  "elements": [
    { "tag": "markdown", "content": "**Dan，T-001 已完成测试、staging 部署成功，请审批生产上线。**\n- 测试结果：12/12 通过\n- staging 冒烟：通过（latency p95=82ms）\n- 回滚指令：见 [DEPLOY.md](...)" },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "批准上线" }, "value": { "action": "approve", "task": "T-001", "gate": "prod_deploy" }, "type": "danger" },
      { "tag": "button", "text": { "content": "驳回" }, "value": { "action": "reject", "task": "T-001", "gate": "prod_deploy" } },
      { "tag": "button", "text": { "content": "查看 DEPLOY.md" }, "url": "..." }
    ]}
  ]
}
```

### 类别 3：告警卡片（死信、测试挂、冲突）

```json
{
  "header": { "title": { "content": "⚠ T-001 · blocked · qa 测试失败" }, "template": "red" },
  "elements": [
    { "tag": "markdown", "content": "**Bob，T-001 的集成测试挂了：**\n```\nFAIL: TestOAuthCallback\nExpected: 200\nGot: 500 (panic: nil pointer)\n```\n详见 [QA.md](...)" },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "我处理" }, "value": { "action": "ack", "task": "T-001" } },
      { "tag": "button", "text": { "content": "转给他人" }, "value": { "action": "reassign", "task": "T-001" } }
    ]}
  ]
}
```

### 类别 4：日/周报卡片

```json
{
  "header": { "title": { "content": "2026-04-16 日报 · 你的关注事项" }, "template": "grey" },
  "elements": [
    { "tag": "markdown", "content": "**需要你今天行动的事项**\n- 🔴 T-001 等你审批生产上线（已等 12h）\n- 🟡 T-044 Bob 在等你澄清需求（昨日 20:03 起）\n\n**昨日动态**\n- ✅ 上线 1 项（T-030）\n- 🆕 新增 2 项（T-043, T-044）\n- 🔧 进行中：3 项" },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "查看完整日报" }, "url": "..." }
    ]}
  ]
}
```

### 类别 5：澄清卡片（下游 agent 问 PM）

```json
{
  "header": { "title": { "content": "T-001 · dev-agent 请教需求问题" }, "template": "blue" },
  "elements": [
    { "tag": "markdown", "content": "**Alice，Bob 的 dev-agent 在 T-001 遇到歧义：**\n> PRD 第 2.3 节没说错误码策略——是沿用 401 还是新增？\n\n他已知：\n- 其他接口统一用 401\n- OAuth 规范建议 invalid_grant 用 400" },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "沿用 401" }, "value": { "action": "answer_clarification", "task": "T-001", "answer": "沿用 401" } },
      { "tag": "button", "text": { "content": "新增 400 invalid_grant" }, "value": { "action": "answer_clarification", "task": "T-001", "answer": "新增 400 invalid_grant" } },
      { "tag": "button", "text": { "content": "我自己补一段" }, "value": { "action": "open_chat", "task": "T-001" } }
    ]}
  ]
}
```

## 行动按钮 callback 规范

按钮点击 → 飞书推 webhook 到 bus → bus 解析 `value` JSON → 执行对应业务逻辑：

| `action` 值 | 参数 | bus 行为 |
|-------------|------|---------|
| `approve_all` | `tasks: [...]` | 对每个任务的 requirement 门写 approved |
| `approve` | `task`, `gate` | 对指定任务指定门写 approved |
| `reject` | `task`, `gate` | 弹出回复框让人填 reason；提交后写 rejected + 原因 |
| `review_individually` | 无 | 依次推单任务的审阅卡片 |
| `ack` | `task` | 记到 `executions` 里"人类已确认"，减低同任务告警频率 |
| `reassign` | `task` | 弹出选人；改 owner_human |
| `answer_clarification` | `task`, `answer` | 把 answer 写进 PRD 里对应的回问块 → bus 发 clarification_resolved |
| `open_chat` | `task` | 在 bot 会话里开启一个聚焦该任务的对话模式 |

## 长内容的处理

单个卡片 elements 的总 markdown 内容 **≤ 1500 字符**。超过：
- 摘要保留 ≤ 1000 字符
- 剩余改为"查看全文"按钮跳转 Git web
- 不要用多卡片轰炸

## 勿扰时段（quiet hours）

- 读 `people/<owner>.md` 的 `quiet_hours` 字段（格式 `HH:MM-HH:MM`）
- 在此时段内，**仅 `red`（告警）类别**的卡片推送
- 其他类别排队到勿扰结束推送；若 P0 优先级的任务相关卡片，勿扰也不抑制

## 修改此契约的同步清单

- [ ] `agents/_shared/memory/protocol_feishu_card.md`
- [ ] `agents/reporter-agent/memory/reference_distribution.md`（勿扰规则重复）
- [ ] 所有 agent 的 CLAUDE.md（"如何推送卡片"的章节）
- [ ] bus 的飞书 webhook 处理器（按钮 callback 解析）
