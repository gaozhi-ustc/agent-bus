# 契约 · 任务 md frontmatter

**权威定义：** 所有 `projects/<project>/tasks/T-*.md` 文件必须含以下 frontmatter。agent 读写、bus 解析、人类编辑都以本文档为准。

## 必填字段

| 字段 | 类型 | 取值空间 | 示例 | 校验规则 |
|------|------|---------|------|---------|
| `id` | string | `T-\d{3,}`（T 加 3 位以上数字） | `T-001`、`T-1042` | 全仓库唯一；与文件名一致 |
| `title` | string | 任意单行文本 | `登录接口支持 OAuth` | ≤80 字符；不含换行 |
| `type` | enum | `feature` / `bug` / `tech-debt` / `doc` | `feature` | 只能是四个值之一 |
| `state` | enum | 见 [state-machine.md](state-machine.md) 的 9 个状态 | `dev-in-progress` | 流转必须合法 |
| `owner_human` | string | 员工 id（对应 `people/<id>.md` 的 frontmatter.id） | `bob` | `people/<id>.md` 必须存在 |
| `priority` | enum | `P0` / `P1` / `P2` | `P1` | P0 = 阻塞性紧急；P1 = 正常；P2 = 可延后 |
| `created` | date | ISO 8601 日期 | `2026-04-16` | 不晚于今日 |

## 可选字段

| 字段 | 类型 | 默认 | 说明 |
|------|------|------|------|
| `due` | date (ISO 8601) | 无 | 验收截止；过期由 reporter 日报置顶 |
| `parent_meeting` | string (path) | 无 | 关联的会议纪要路径，例 `meetings/2026-04-16-需求评审.md` |
| `artifacts` | object | `{prd:null, dev:null, qa:null, deploy:null}` | 各工种产出文档的路径，见下 |
| `approvals` | object | `{requirement:"pending", prod_deploy:"pending"}` | 审批门状态，见下 |
| `last_agent_note` | string | 无 | agent 最近一次回写的一句话摘要（方便扫视） |
| `blocked_by` | array | `[]` | 阻塞原因（可为任务 ID 或自由字符串） |

## 子 schema：`artifacts`

```yaml
artifacts:
  prd: tasks/T-001/PRD.md        # string | null
  dev: tasks/T-001/DEV.md
  qa: null                        # 尚未产出用 null
  deploy: null
```

四个键固定：`prd` / `dev` / `qa` / `deploy`。值要么是指向存在文件的相对路径，要么是 `null`。禁止其他键名。

## 子 schema：`approvals`

两个门：`requirement`（需求评审）、`prod_deploy`（生产部署）。每个门的值格式：

| 值 | 含义 |
|----|------|
| `pending` | 尚未决议 |
| `approved-by-<user>@<ISO8601>` | 已批准，示例：`approved-by-alice@2026-04-16T11:02:00Z` |
| `rejected-by-<user>@<ISO8601>` | 已拒绝；任务 md 正文必须含"驳回理由"段 |

`<user>` 必须等于 `people/<user>.md` 存在的员工 id。时间戳必须为 UTC ISO 8601。

## 非法 / 边界案例

| 场景 | 结果 |
|------|------|
| `state` 跳过中间态（如 `draft` → `deployed`） | bus 拒绝并回退，audit_log 记录 |
| `artifacts.dev` 指向不存在的文件 | bus 在 `executions` 中记警告，不中断 |
| `approvals.requirement` 值 `approved-by-mallory@...` 而 `people/mallory.md` 不存在 | 视为 invalid，门视为未通过 |
| `owner_human` 拼写错误 | 订阅路由不命中任何 agent，reporter 日报置顶 |
| `id` 与文件名不一致 | bus 启动时校验失败，终止路由 |
| frontmatter 解析失败（缺 `---` 终止符等） | bus 视为不合法任务，跳过该文件的事件合成 |

## 完整样例

`projects/demo-ecommerce/tasks/T-001.md`：

```markdown
---
id: T-001
title: 登录接口支持 OAuth
type: feature
state: dev-in-progress
owner_human: bob
priority: P1
created: 2026-04-16
due: 2026-04-22
parent_meeting: meetings/2026-04-16-需求评审.md
artifacts:
  prd: tasks/T-001/PRD.md
  dev: tasks/T-001/DEV.md
  qa: null
  deploy: null
approvals:
  requirement: approved-by-alice@2026-04-16T11:02:00Z
  prod_deploy: pending
last_agent_note: "dev-agent: feature 分支已开，等待测试"
---

## 摘要
为移动端登录接入 OAuth 2.0，支持微信/飞书两方。

## 🤖 【交办给 dev-agent】
- [ ] 按 PRD 第 2 节实现 /oauth/login
- [ ] 沿用现有 JWT 中间件
- 截止：2026-04-22
```

## 修改此契约的同步清单

若本文件的字段/语义变更，必须同步更新以下文件：

- [ ] `agents/_shared/memory/protocol_frontmatter.md`（快速参考副本）
- [ ] `docs/contracts/state-machine.md`（若 state 枚举变）
- [ ] `docs/contracts/approval-gates.md`（若 approvals 格式变）
- [ ] `.agent-bus/subscriptions.yaml.example`（若订阅按某字段过滤）
- [ ] `.agent-bus/schema.sql`（若 approvals 表结构变）
- [ ] `projects/demo-ecommerce/tasks/T-001.md` 等所有样例（保持一致）
