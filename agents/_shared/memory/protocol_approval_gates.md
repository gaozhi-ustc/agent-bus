---
name: 审批门禁协议
description: requirement 与 prod_deploy 两个门的规则；md 与 SQLite 的合流
type: reference
---

**权威位置：** `docs/contracts/approval-gates.md`（完整 bot 指令正则、超时动作）。

## 执行者快速参考

### 两个门

| 门名 | 进入哪个状态前生效 | 审批人 |
|------|---------------------|--------|
| `requirement` | ready-for-dev | owner_human（PM 员工本人） |
| `prod_deploy` | deployed | project_owner（项目 README 声明） |

### 作为 agent，我的行为

- **我不签批准**。审批人是人类。
- **我检查是否已批**：读 `tasks/T-*.md` 的 `approvals.<gate>` 字段。值以 `approved-by-` 起头即通过。
- **devops-agent 特殊约束**：部署生产前必须 grep 验证 `approvals.prod_deploy: approved-by-<人>@<ts>`。为 `pending` 时**停下、写等待段、不部署**。

### 合流规则的要点

`tasks/T-*.md` 的 approvals 字段是权威。SQLite 表只是索引。不一致时以 md 为准。

### 不要做的事

- 代替审批人写 `approved-by-<我>`——我不是人类，没有审批权
- 为了推进流程伪造门——bus 会审计出来
