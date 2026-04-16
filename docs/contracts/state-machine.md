# 契约 · 状态机

**权威定义：** `tasks/T-*.md` 的 frontmatter `state` 字段合法值、流转规则、触发主体。

## 状态集（9 个 + 3 个终态）

| 状态 | 语义 |
|------|------|
| `draft` | 初创；信息可能不完整；PM agent 写入 |
| `requirement-review` | 等 PM 员工审核需求门 |
| `ready-for-dev` | 需求门已通过，等待 dev agent 接手 |
| `dev-in-progress` | dev agent 工作中 |
| `ready-for-qa` | dev 产出完成，等待 qa agent |
| `qa-in-progress` | qa agent 工作中 |
| `ready-for-deploy` | 测试通过，等待 devops agent |
| `deployed` | 生产已上线（终态-成功） |
| `rejected` | 需求被驳回（终态） |
| `blocked` | 阻塞中；必须含 blocked_by 字段 |
| `cancelled` | 主动取消（终态） |

`deployed` / `rejected` / `cancelled` 是终态，不再流转。`blocked` 可恢复到阻塞前的状态。

## 合法流转图

```dot
digraph state_machine {
  rankdir=LR;
  node [shape=box];

  draft -> "requirement-review";
  "requirement-review" -> "ready-for-dev" [label="requirement gate ✓"];
  "requirement-review" -> rejected [label="human rejects"];
  "requirement-review" -> draft [label="rework"];

  "ready-for-dev" -> "dev-in-progress" [label="dev-agent picks up"];
  "dev-in-progress" -> "ready-for-qa" [label="dev done"];
  "dev-in-progress" -> blocked [label="回问 / 冲突"];

  "ready-for-qa" -> "qa-in-progress" [label="qa-agent picks up"];
  "qa-in-progress" -> "ready-for-deploy" [label="all tests pass"];
  "qa-in-progress" -> blocked [label="缺陷"];

  "ready-for-deploy" -> deployed [label="prod_deploy gate ✓"];

  blocked -> "dev-in-progress" [label="回问得解，继续"];
  blocked -> "qa-in-progress" [label="缺陷修复完"];
  blocked -> cancelled [label="放弃"];

  draft -> cancelled [label="PM cancels"];
  "ready-for-dev" -> cancelled;
}
```

## 每条流转的触发主体

### 自动流转（agent 主动 suggest，bus 审校后写入）

| From → To | 触发 agent | bus 前置校验 |
|-----------|-----------|--------------|
| `draft` → `requirement-review` | pm-agent 产出 PRD 草稿 | artifacts.prd 非空 |
| `ready-for-dev` → `dev-in-progress` | dev-agent 认领 | 无 |
| `dev-in-progress` → `ready-for-qa` | dev-agent 完成 | artifacts.dev 非空 |
| `ready-for-qa` → `qa-in-progress` | qa-agent 认领 | 无 |
| `qa-in-progress` → `ready-for-deploy` | qa-agent 全绿 | artifacts.qa 非空且无 blocker |
| `qa-in-progress` → `blocked` | qa-agent 发现缺陷 | blocked_by 必填 |
| `*` → `blocked` | 任意 agent 写回问块 | blocked_by 必填 |

### 审批门流转（bus 检查 approvals 后写入）

| From → To | 门 | 审批人 |
|-----------|----|--------|
| `requirement-review` → `ready-for-dev` | `requirement` | `owner_human`（PM 员工本人） |
| `ready-for-deploy` → `deployed` | `prod_deploy` | `project_owner`（项目 README 声明） |

### 人工流转（人类通过 bot 指令）

| From → To | 指令样例 |
|-----------|---------|
| `requirement-review` → `rejected` | "驳回 T-001，理由 XX" |
| `requirement-review` → `draft` | "T-001 打回重做" |
| `blocked` → 恢复 | "T-001 解除阻塞" |
| `*` → `cancelled` | "T-001 不做了" |

## `suggest_next_state` 语义

agent **绝不直接写** `state` 字段。而是：

1. 在产出的 md 的"执行记录"块里声明 `suggest_next_state: <X>`
2. commit push
3. bus 解析 commit diff，发现是合法流转 + 前置校验通过 + 审批门满足 → 改 `state` 字段并 commit
4. bus 发合成事件 `task.state_changed`（由订阅者消费）

若校验或审批不通过，bus 留 state 不动，并在 audit_log 记警告 + 触发 bot 通知（发给相关方）。

## 回退允许性

| 场景 | 允许？ | 约束 |
|------|--------|------|
| 自动倒流（非 cancelled） | 否 | 例如 `deployed` → `ready-for-qa` 不允许 |
| 人类主动打回（`requirement-review` → `draft`） | 是 | 必须含 reason 字段写回 md 正文 |
| blocker 解除恢复（`blocked` → 之前状态） | 是 | blocker 必须已在 md 中标记为"已解决" |
| 误操作复原 | 否 | 通过新建修复任务完成，不回退原任务 |

## 15 个典型流转场景（附样例日志条目）

1. 新需求从会议提取 → `draft`；`audit_log: pm-agent created T-043 state=draft`
2. PM 补齐 PRD，推 draft → `requirement-review`
3. Alice 审阅 → `approvals.requirement=approved-by-alice@...` → `ready-for-dev`
4. Bob 的 dev agent 唤醒 → `dev-in-progress`
5. dev 发现 PRD 矛盾 → 写回问块 → bus 合成事件 → state → `blocked`，blocked_by="需求歧义"
6. PM 澄清回填 → dev 重启 → 回到 `dev-in-progress`
7. dev 完成 → `ready-for-qa`
8. qa 起跑 → `qa-in-progress`
9. 测试挂 → `blocked`，blocked_by="集成测试失败：详见 QA.md"
10. 修复 → `qa-in-progress` → 全绿 → `ready-for-deploy`
11. Dan 审批生产 → `approvals.prod_deploy=approved-by-dan@...` → `deployed`
12. docs agent 被唤醒（订阅 deployed）→ 写文档 → 无 state 变化（已是终态）
13. 次日 reporter 日报统计到该任务已 deployed
14. 某需求客户撤回 → 人工 bot "T-044 不做了" → state=`cancelled`，原因写 md
15. draft 任务 PM 一直没补 → 72h 后 reporter 置顶提醒

## 修改此契约的同步清单

- [ ] `agents/_shared/memory/protocol_state_machine.md`
- [ ] `docs/contracts/frontmatter.md`（state 枚举）
- [ ] `docs/contracts/approval-gates.md`（门的 required_before_state）
- [ ] `.agent-bus/subscriptions.yaml.example`（state 过滤条件）
- [ ] `docs/runbooks/event-types.md`（task.state_changed 合成规则）
