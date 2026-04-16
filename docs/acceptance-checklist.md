# 验收清单

对应 spec 第 6.5 节"成功判定"三条，展开为可逐项打勾的清单。
真实实施时按顺序验证，记录"验证者 / 日期 / 结果"。

---

## 条 1：闭环跑通

按 `docs/runbooks/e2e-demo.md` 的 T0-T14 时间线，在测试环境一次性完成（允许人工介入审批点）。

| 时间点 | 事件 | 验证方法 | 验证者 | 日期 | 结果 |
|--------|------|---------|--------|------|------|
| T0 | 会议结束 | 触发真实会议或 mock 事件 | | | ☐ |
| T1 | 飞书 webhook 推送 | `events` 表新增 `feishu.meeting_ended` 记录 | | | ☐ |
| T2 | 妙记落盘 | `projects/demo-ecommerce/meetings/*.md` 出现新文件 + commit | | | ☐ |
| T3 | pm-agent 启动产出草稿 | 新增 `tasks/T-<X>.md` + `tasks/T-<X>/PRD.md` + 审阅卡片推送 | | | ☐ |
| T4 | Alice 批准 | `approvals` 表有 decision=approved；state=ready-for-dev | | | ☐ |
| T5 | dev-agent 识别疑点写回问 | DEV.md 含 ⚠️【回问 pm-agent】块；state 不动；events 有 clarification_needed | | | ☐ |
| T6 | pm-agent 推澄清卡片 | `open_clarifications.md` 新增；Alice bot 收到卡片 | | | ☐ |
| T7 | Alice 答 | PRD sources 追加；DEV 回问下有 `### 回答` 小节 | | | ☐ |
| T8 | dev-agent 完成实现 | 新分支 + PR URL；DEV.md 完整版；state=ready-for-qa | | | ☐ |
| T9 | qa-agent 测试并发现缺陷 | QA.md 有缺陷清单；state=blocked；Bob 收告警卡片 | | | ☐ |
| T10 | Bob 修复，QA 复测通过 | state 回到 ready-for-qa 然后 ready-for-deploy | | | ☐ |
| T11 | devops 部署 staging | DEPLOY.md staging 段；Dan 收审批卡片 | | | ☐ |
| T12 | Dan 批准并部署 prod | approvals.prod_deploy=approved；state=deployed；DEPLOY.md 含回滚指令 | | | ☐ |
| T13 | docs-agent 更新文档 | `docs/user-guide/` 和 `docs/api/` 有 diff；新建 release-notes | | | ☐ |
| T14 | reporter 次日日报 | `reports/daily/*.md` 生成；4 张个性化卡片 + 1 张群卡片推送 | | | ☐ |

**全部通过 → 条 1 成立**

---

## 条 2：PM agent 能力深度（原型重点）

PM agent 能从同一场会议中识别"新增 / 补充 / 冲突"三类语义，且每条产出都可追溯回妙记行号。

### 2.1 新增识别

**测试方法：** 准备一份会议纪要（模拟）含明确的新需求陈述，例如："我们下周要做一个客户导出订单的功能"。

**期望：**
- [ ] pm-agent 在 `projects/*/tasks/` 下新建一个 `T-<NNN>.md`
- [ ] 对应 PRD.md 的 `sources:` 数组含指向妙记某行范围（`#L<n>-<n>`）
- [ ] 该 PRD 未命中任何现有任务（语义检索结果为空）

### 2.2 补充识别

**测试方法：** 在同场会议里也讨论一个**已存在**的任务（如 T-001），补充新信息（"登录功能要支持 Apple ID"）。

**期望：**
- [ ] pm-agent 没有创建新 T-<X>.md
- [ ] 而是生成了 T-001/PRD.md 的 diff（或新版本 v1.1）
- [ ] 新增内容的 sources 含妙记行号
- [ ] 追溯：从 PRD 中新增段落能反查到妙记具体行

### 2.3 冲突识别

**测试方法：** 会议里有一句与现有 PRD 矛盾的话（"咱们还是只做 Excel，不做 CSV"，而 PRD 说"CSV + Excel"）。

**期望：**
- [ ] pm-agent 识别出冲突（不是盲目覆盖）
- [ ] 发 `task.conflict_detected` 事件
- [ ] 给 Alice 推"重大变更"卡片（类别 1 的特殊形式，含 diff 预览）
- [ ] 在 Alice 确认前，旧 PRD 内容不删除

### 2.4 溯源严格性

**测试方法：** 随机抽查 PRD 中 3 段内容，核对 sources 字段指向位置是否真实含有对应原文。

**期望：**
- [ ] 每段内容的 sources 都指向存在的文件
- [ ] 锚点（`#L<n>`）在文件里可定位到
- [ ] 原文确实包含能支撑该段 PRD 内容的信息（非编造）

**全部 4 小条通过 → 条 2 成立**

---

## 条 3：故障可恢复

### 3.1 幂等性

**测试方法：** 让 bus 同一事件（同 event_id）触发同一 agent 两次。

**期望：**
- [ ] `executions` 表只有一条 succeeded 记录（另一条应被幂等拒绝，标 `duplicate`）
- [ ] Git 仓库**没有重复 commit**
- [ ] 任务 md 没有被重复产出（例如同一回合没被写两次执行记录块）

### 3.2 worker crash 恢复

**测试方法：** 在某 agent 执行中途（已登记 running，尚未 commit）强制 kill 进程。

**期望：**
- [ ] bus 的 reaper 在 N 分钟内检测到 stale running
- [ ] 自动标 `failed` + 重试
- [ ] 重试时从头执行，不会产出一半的 md（要么整个产出要么没有）
- [ ] 最终成功 → 只有一个成功 commit

### 3.3 Git push 失败恢复

**测试方法：** 人为造一个 push 冲突（bus 拉取后，人类先 push 一个同文件 commit）。

**期望：**
- [ ] agent push 失败后自动 rebase 重试
- [ ] 重试成功（若没真正冲突）或标 `failed` 后再重试（若真冲突）
- [ ] 没有丢 commit；没有重复 commit

### 3.4 事件不丢失

**测试方法：** 关闭 bus 10 分钟后重启，期间飞书 webhook 推送了若干事件。

**期望：**
- [ ] 飞书的 webhook 重投（飞书开放平台会重试未收 200 的 webhook）
- [ ] bus 重启后 events 表完整接收到所有事件
- [ ] 对应的 agent 最终都被唤醒执行一次

**全部 4 小条通过 → 条 3 成立**

---

## 辅助检查（非硬性但建议）

| 项目 | 通过条件 | 验证方法 | 结果 |
|------|---------|---------|------|
| Agent 元文件完整 | 每个 agent 都有 CLAUDE.md + memory/MEMORY.md | `ls agents/*/CLAUDE.md agents/*/memory/MEMORY.md` | ☐ |
| Contracts 覆盖 | 6 份 contracts 都存在 | `ls docs/contracts/*.md` | ☐ |
| Runbooks 齐全 | event-types / e2e-demo / troubleshooting 都有 | `ls docs/runbooks/` | ☐ |
| 配置模板在位 | schema.sql / subscriptions / policies 的 .example 都有 | `ls .agent-bus/*` | ☐ |
| 样例项目可读 | projects/demo-ecommerce/ 目录的 md 自洽 | 人工走查 | ☐ |
| 无占位符残留 | 无 TBD / TODO / XXX（验收清单的空格除外） | `grep -rn "TBD\|TODO\|XXX" --exclude-dir=.git .` | ☐ |
| 内链不破 | Markdown 链接指向存在的路径 | 手动扫或用工具 | ☐ |
| Spec 与实现对齐 | 本验收清单每项都能在 spec 里找到对应章节 | 人工对照 | ☐ |

---

## 最终签署

| 角色 | 验证者 | 日期 | 签字 / 结果 |
|------|--------|------|------------|
| 条 1 负责人 | | | |
| 条 2 负责人 | | | |
| 条 3 负责人 | | | |
| 项目负责人（总验收） | | | |
