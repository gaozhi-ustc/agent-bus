# Runbook · 端到端演练脚本

**用途：** 展示一个需求从"开会"到"上线"的完整流程；作为验收基准。

**演练场景：** Alice 开完需求评审会议后，T-001（OAuth 登录）从 0 到生产上线的全过程。

**涉及样例文件：** 全部参照 `projects/demo-ecommerce/` 目录。真实演练前应先把 T-001 的 state 和 artifacts 重置到初始状态。

---

## 时间线（T0 → T14）

> 🔎 每步都含：**触发事件 → 涉及文件 → 执行者 → 期望产出 → 可检查的 signal**。
> 若某步的产出不符合"期望"，跳去末尾"排查索引"。

### T0 · 15:00 —— 会议结束

- **触发：** 真实会议（线下或飞书会议）在此时结束
- **执行者：** 无（人类）
- **产出：** 无（等下一步）

---

### T1 · 15:02 —— 飞书推 `vc.meeting.meeting_ended_v1` webhook

- **触发：** 飞书服务内部
- **执行者：** feishu
- **涉及：** agent-bus 的 `POST /webhook/feishu/event`
- **期望产出：** bus 收到事件，落 `events` 表一条
- **signal：** `SELECT * FROM events WHERE type='feishu.meeting_ended' ORDER BY ts DESC LIMIT 1;` 有记录
- **排查：** 若 bus 无记录 → 检查 webhook 签名验签 + bus 进程健康

### T2 · 15:04 —— 妙记拉取与落盘

- **触发：** bus 主动轮询妙记就绪（间隔 30s）
- **执行者：** bus（system actor）
- **涉及：**
  - API: `GET /minutes/v1/minutes/<id>/transcript?format=markdown`
  - 写文件: `projects/demo-ecommerce/meetings/2026-04-16-需求评审.md`
  - commit: `[event=sys-<ts>] [task=multi] [agent=bus] sync: minutes 2026-04-16-需求评审`
- **期望产出：**
  - md 文件包含 frontmatter + AI 摘要 + 转写正文（带 `<a id="L<n>"/>` 锚点）
  - events 表新增 `minutes.ready`
  - audit_log 条目 `actor=system, action=synced_minutes, target=meetings/...`
- **signal：**
  - `ls -la projects/demo-ecommerce/meetings/*.md`（应见新文件）
  - `git log --oneline -1` 展示 sync commit
- **排查：** 若超 30 分钟仍未就绪 → 见 troubleshooting.md "妙记长时间不就绪"

---

### T3 · 15:04 —— pm-agent-alice 被唤醒处理 `minutes.ready`

- **触发：** bus 按 `subscriptions.yaml` 路由
- **执行者：** pm-agent-alice（Claude Code session）
- **涉及：**
  - 读 meetings/*.md
  - 识别 2 条候选需求 + 1 条缺陷
  - 对每条做语义检索（对比现有 tasks/）
  - 生成草稿 → `tasks/T-043.md`, `tasks/T-044.md`, `tasks/T-030.md 补丁`
  - commit: `[event=<evt>] [task=multi] [agent=pm-agent-alice] feat: draft requirements from 2026-04-16 meeting`
  - 推审阅卡片（类别 1，type="blue"）给 Alice 的 bot
- **期望产出：**
  - 新文件：`tasks/T-043.md`, `tasks/T-044.md`
  - 现有文件：`tasks/T-030.md` 已更新
  - Alice 的 bot 收到一条审阅卡片（展示 3 项变更）
- **signal：**
  - `git diff HEAD~1 HEAD -- projects/*/tasks/`（看到 3 个文件的改动）
  - 查 executions 表：`agent=pm-agent-alice, status=succeeded`

---

### T4 · 15:20 —— Alice 点「全部批准」

- **触发：** Alice 在 bot 卡片按钮点击
- **执行者：** Alice（人类）→ bus（通过 callback）
- **涉及：**
  - bus 接收飞书 action callback: `{action: "approve_all", tasks: [T-043, T-044, T-030]}`
  - 对每个任务写 `approvals.requirement: approved-by-alice@<ts>`
  - suggest_next_state: ready-for-dev（bus 流转）
  - commit: `[event=<evt>] [task=multi] [agent=bus] chore: record Alice approval for 3 tasks`
  - 发 `task.approval_granted` × 3 事件
  - 发 `task.state_changed` × 3 事件（requirement-review → ready-for-dev）
- **期望产出：**
  - 3 个任务 md 的 frontmatter `state=ready-for-dev, approvals.requirement=approved-by-alice@...`
  - approvals 表有 3 条 decision=approved
- **signal：**
  - `grep -l "state: ready-for-dev" projects/*/tasks/T-04*.md T-030.md`
  - `SELECT * FROM approvals WHERE decision='approved' AND decided_at > datetime('now','-1 hour');`

---

### T5 · 15:21 —— dev-agent-bob 被唤醒处理 T-043

- **触发：** `task.state_changed` to `ready-for-dev`，owner_human=bob
- **执行者：** dev-agent-bob
- **涉及：**
  - 读 PRD.md 发现 "错误码策略" 不明确（示例中假设）
  - 不开分支，而是在 DEV.md 写回问块
  - commit: `[event=<evt>] [task=T-043] [agent=dev-agent-bob] feat: initial analysis with clarification request`
- **期望产出：**
  - `tasks/T-043/DEV.md` 含 `## ⚠️ 【回问 pm-agent】` 块
  - state 不动（仍 ready-for-dev）
  - bus 合成 `task.clarification_needed`
- **signal：**
  - `grep "回问 pm-agent" projects/*/tasks/T-043/DEV.md`
  - events 表有 `task.clarification_needed`

### T6 · 15:22 —— pm-agent 收到回问，推澄清卡片

- **触发：** `task.clarification_needed` where target_agent=pm-agent
- **执行者：** pm-agent-alice
- **涉及：**
  - 读 DEV.md 的回问块（问题 + 上下文）
  - 判断无法从现有信息自答 → 推澄清卡片（类别 5）给 Alice
- **期望产出：**
  - Alice bot 收到卡片（含问题 + 3 个候选按钮）
  - `open_clarifications.md` 新增一条
- **signal：** `grep "T-043" agents/pm-agent-alice/memory/open_clarifications.md`

### T7 · 15:35 —— Alice 答"沿用 401"

- **触发：** 卡片按钮
- **执行者：** Alice → pm-agent-alice → bus
- **涉及：**
  - pm-agent 更新 PRD.md（sources 追加 `im/alice/2026-04-16.md#msg_clarification_401`）
  - 在 DEV.md 的回问块下追加 `### 回答 · pm-agent-alice · <ts>: 沿用 401`
  - commit
  - bus 发 `task.clarification_resolved`
- **期望产出：** PRD sources 和 DEV 回问都更新
- **signal：** `git diff HEAD~1 HEAD -- projects/*/tasks/T-043/`

---

### T8 · 15:36 —— dev-agent 继续实现

- **触发：** `task.clarification_resolved` target=dev-agent-bob
- **执行者：** dev-agent-bob
- **涉及：**
  - `git checkout -b feat/T-043-oauth`
  - 写代码（模拟）、跑测试、开 PR
  - 写 DEV.md（完整版：实现摘要 + 关键决策 + diff + PR 链接）
  - commit with `suggest_next_state: ready-for-qa`
- **期望产出：**
  - 新分支 + commits
  - PR URL 写入 DEV.md frontmatter
  - bus 验证 artifacts.dev 非空 → 写 state=ready-for-qa
  - 发 `task.state_changed` to ready-for-qa
- **signal：**
  - `git branch | grep feat/T-043`
  - `grep "state: ready-for-qa" projects/*/tasks/T-043.md`

---

### T9 · 15:42 —— qa-agent-carol 起跑测试

- **触发：** `task.state_changed` to ready-for-qa
- **执行者：** qa-agent-carol
- **涉及：**
  - checkout dev branch
  - 生成测试计划 → 跑 `make test` / `make integration-test` / `make e2e`
  - **假设 1 个集成测试挂了**：写 QA.md 的缺陷清单
  - suggest_next_state: blocked，blocked_by: "集成测试失败：TestOAuthCallback panic"
- **期望产出：**
  - QA.md 含缺陷清单
  - state → blocked
  - Bob 的 bot 收到 red 告警卡片（类别 3）
- **signal：**
  - `grep "state: blocked" projects/*/tasks/T-043.md`
  - `SELECT * FROM executions WHERE agent='qa-agent-carol' AND status='succeeded';`

---

### T10 · 16:05 —— Bob 修复

- **触发：** Bob 在 bot 说"我来处理 T-043"
- **执行者：** Bob → dev-agent-bob
- **涉及：**
  - 分析日志 → 定位 panic（nil pointer）
  - 修复代码 → 新 commit（同分支）
  - DEV.md 追加新的执行记录块
  - suggest_next_state: ready-for-qa（bus 流转回去）

再次触发 qa-agent-carol 回归 → 全绿 → state → ready-for-deploy

---

### T11 · 16:30 —— devops-agent-dan 部署 staging

- **触发：** `task.state_changed` to ready-for-deploy
- **执行者：** devops-agent-dan
- **涉及：**
  - 读 approvals.prod_deploy = pending → 不部署 prod
  - 合 PR，打 tag，部署 staging
  - 冒烟通过
  - 写 DEPLOY.md 的 staging 段
  - 推审批卡片（类别 2）给 Dan，含"staging 测试结果、回滚指令"
- **期望产出：**
  - staging 上 T-043 的 tag 已部署
  - Dan bot 收到 orange 审批卡片

### T12 · 17:10 —— Dan 批准生产

- **触发：** 卡片按钮
- **执行者：** Dan → bus
- **涉及：**
  - 写 `approvals.prod_deploy: approved-by-dan@<ts>`
  - bus 发 `task.approval_granted` gate=prod_deploy
  - devops-agent 二次唤醒 → 部署 prod → 健康检查 10min → 写 DEPLOY.md 的 prod 段
  - suggest_next_state: deployed
- **期望产出：** state=deployed；DEPLOY.md 含回滚指令
- **signal：** `grep "state: deployed" projects/*/tasks/T-043.md`

---

### T13 · 17:15 —— docs-agent 更新用户文档

- **触发：** `task.state_changed` to deployed
- **执行者：** docs-agent
- **涉及：**
  - 读 PRD + DEV
  - 判断：功能变更影响 `docs/user-guide/account/login.md`；新增了 API 故影响 `docs/api/users.md`；发版故新建 `docs/release-notes/2026-04-16-T-043.md`
  - 生成 diff + 新文件
  - 写 `tasks/T-043/DOCS.md`
  - commit（不触发 state 流转，deployed 是终态）
- **期望产出：** docs/ 下三处更新；DOCS.md 总账

---

### T14 · 次日 09:00 —— reporter-agent 日报

- **触发：** `cron.tick` tag=daily
- **执行者：** reporter-agent
- **涉及：**
  - 收集昨日所有 state 变化、executions 异常、approvals
  - 按项目 + 按员工聚合
  - 写 `reports/daily/2026-04-17.md`
  - 通过各自 bot 个性化推送（Alice 看到"昨日上线 T-043"；Bob 看到"T-001 进行中"；Carol 看到"待测试 0 项"；Dan 看到"部署 1 次"）
  - 在 demo-ecommerce-team 群推总览卡片
- **期望产出：** `reports/daily/2026-04-17.md` 存在；4 张个性化卡片 + 1 张群卡片

---

## 验收条件（T0-T14 全部满足）

- [ ] 14 个时间点的 commit 都存在且格式合规
- [ ] 每个 agent 的 `executions` 表均有 succeeded 记录
- [ ] approvals 表有 2 条 approved（requirement + prod_deploy）
- [ ] audit_log 覆盖从 sync minutes 到最终 deployed 的全过程
- [ ] 没有 dead letter

---

## 排查索引

| 现象 | 可能原因 | 去哪看 |
|------|---------|-------|
| T1 无记录 | webhook 签名验证失败 / bus 不可达 | `.agent-bus/logs/webhook.log` |
| T2 妙记不就绪 | 妙记 API 失败 / 权限 | `troubleshooting.md#妙记长时间不就绪` |
| T3 pm-agent 未启动 | 订阅路由未命中 | `SELECT * FROM subscriptions_state WHERE agent='pm-agent-alice';` |
| T5 dev-agent 无产出 | scope 报错 / PRD 读不到 | executions.error 字段 |
| T8 state 不流转 | artifacts 校验失败 / suggest 未识别 | audit_log + commit message 里有无 suggest_next_state |
| T9 测试无法运行 | docker 依赖 / 权限 | `troubleshooting.md#集成测试环境` |
| T11 staging 部署失败 | 镜像构建 / k8s 配置 | `troubleshooting.md#部署失败` |
| T14 日报未推送 | cron 未触发 / 勿扰时段 | 检查 cron 调度器状态 + `people/*.md` 的 quiet_hours |

---

## 原型演练的简化

本演练在**无真实飞书 / 无真实代码仓库 / 无真实 CI** 的原型阶段是纯 md 级别的演练：
- "飞书 webhook" → 用 `curl -X POST` 模拟
- "妙记 API" → 用 fixture md 文件代替
- "跑测试" → 用 `echo PASS` 模拟
- "部署" → 用 `touch` 标记模拟

真实实施时按对应位置接入真实服务即可，流程不变。
