# Runbook · 故障处理

**用途：** 常见异常场景的诊断与恢复指引。按"症状"快速索引。

---

## 索引

| 症状 | 章节 |
|------|------|
| agent 进程 crash / 挂起 | 1 |
| 飞书 API 限流 | 2 |
| 妙记长时间不就绪 | 3 |
| Git push 冲突 | 4 |
| 人类驳回 agent 产出 | 5 |
| agent 之间无限回问 | 6 |
| 员工休假 / 审批长时间无响应 | 7 |
| 死信堆积 | 8 |
| 订阅规则未命中 | 9 |
| 集成测试环境 | 10 |
| 部署失败 | 11 |

---

## 1. agent worker 进程 crash / 挂起

### 症状
- `executions` 表里某记录 `status=running` 超过正常时长（一般 > 5 分钟）
- 后续订阅该 agent 的事件堆积

### 诊断
```sql
-- 查运行超 5 分钟的执行
SELECT id, agent, task_id, started_at
FROM executions
WHERE status='running' AND started_at < datetime('now','-5 minutes');
```

### 恢复
1. **自动**：bus 后台 reaper 检测到超 N 分钟的 running，自动标 `failed`，按指数退避重试（1m / 4m / 15m，最多 3 次）
2. **手动**：`agent-bus exec retry <execution_id>` 强制重试
3. **3 次仍失败**：标 `dead` → bot @ 对应人类员工

### 预防
- 给 agent worker 设超时（env: `AGENT_TIMEOUT=300`）
- 监控 Claude API 响应；若集群整体慢，升级 bus 的 reaper 阈值

---

## 2. 飞书 API 限流

### 症状
- webhook / API 调用返回 HTTP 429
- audit_log 出现 `actor=bus, action=rate_limited`

### 诊断
- 查飞书开放平台后台的 QPS 曲线
- 查 bus 的 `executions.error` 字段是否高频 `rate_limited`

### 恢复
1. bus 内置限流桶（默认 20 QPS），自动退避 + 重试
2. 若持续 > 10 分钟：进入**降级模式**
   - 仍接入站 webhook（不丢消息）
   - 暂停出站卡片推送（排队，rate_limit 恢复后补发）
   - reporter 日报置顶"飞书通道降级中"
3. 人工干预：向飞书提升 QPS 配额申请

### 预防
- 合并卡片推送（一次推送聚合多条）
- 日报/周报只在固定时段推，不要分散
- 非紧急告警可 batch

---

## 3. 妙记长时间不就绪

### 症状
- bus 轮询妙记超 30 分钟仍 `status=processing`
- 相关项目的 pm-agent 未被唤醒

### 诊断
- 调 `GET /minutes/v1/minutes/<id>` 查 status
- 看飞书开放平台的用户反馈（是否全局故障）

### 恢复
1. **继续等**：妙记极长会议可能要 1 小时
2. **30 分钟后**：bus 发死信卡片给会议发起人："会议 X 的妙记长时间未生成，请手动确认"
3. **手动**：会议发起人去飞书 UI 点"手动触发妙记生成"
4. **最后兜底**：PM agent 可直接用 IM 采访关键参会人（退化到流 B）

### 预防
- 大会议（> 2 小时）预先拆分
- 使用飞书的"会议摘要"即时功能作为备份

---

## 4. Git push 冲突

### 症状
- agent worker 的 commit 被 push 拒绝（非 fast-forward）
- executions.error 含 `push rejected`

### 诊断
- agent 被唤醒时已拉取了某版本
- 同时有其他 agent / 人类 push 了新 commit

### 恢复
1. **自动**：agent worker 退出前 rebase + 重 push（1 次）
2. 仍冲突 → 视为 conflict，标 `failed`，依赖 bus 的重试
3. 重试时会重新拉取最新，理论上应能成功（除非冲突的是同一文件的同一段）
4. 真实冲突 → 标 `dead`，通知 owner 手动解决

### 预防
- bus 对同一任务 md 的并发更新做串行化（mutex）
- 大型批量操作（如 board.md 聚合）避开业务高峰

---

## 5. 人类驳回 agent 产出（"这版不行"）

### 症状
- 人类在 bot 里说"T-001 打回重做"或"驳回 T-001，理由 XX"

### 诊断
- bus 识别 `task.rework_requested` 事件
- 原因 append 到任务 md 的"驳回记录"段

### 恢复
1. 同 agent 重新被唤醒
2. 读新的"驳回记录"段，识别改进点
3. 生成新的执行记录块（保留历史，不覆盖）
4. 若理由模糊 → 写 ⚠️【回问 <驳回人对应 agent>】

### 预防
- agent 产出前自检"驳回风险"（PRD 覆盖度、溯源完整度）
- 第一次产出建议小范围（例如 PRD v0.1 而非完整 v1.0），降低驳回成本

---

## 6. agent 之间无限回问

### 症状
- 同一任务的 PM agent 和 dev agent 反复回问
- `audit_log` 中同 task 的 `task.clarification_needed` 事件超 3 次

### 诊断
```sql
SELECT target, COUNT(*) FROM audit_log
WHERE action='clarification_needed' AND target LIKE 'T-001%'
AND ts > datetime('now','-1 day') GROUP BY target HAVING COUNT(*) > 3;
```

### 恢复
1. bus 对同一对 agent 的同一任务的回问链深度 > 3 时，标 `dead`
2. 推卡片给 project_owner："T-001 在 pm ↔ dev 之间循环回问，需要人类介入"
3. 人工介入：通常是需求本身不清晰，需要 PM 重写 PRD 一个章节

### 预防
- agent CLAUDE.md 里强化"先自我查找答案"的指令
- PRD 必须含"开放问题"章节；PM agent 提前暴露不确定性

---

## 7. 员工休假 / 审批长时间无响应

### 症状
- `approvals` 表某门 `decision=pending` 超 timeout 时间

### 诊断
```sql
SELECT task_id, gate, decided_at FROM approvals
WHERE decision='pending'
AND datetime('now') > datetime(decided_at, '+72 hours');  -- 以 72h 为例
```

### 恢复
1. **自动**：`timeout_action=escalate` 的门 → reporter 日报置顶
2. **backup 机制**：读 `people/<owner>.md` 的 `backup` 字段；超 timeout 2x 后 bot 询问 backup 是否代审
3. **休假公告**：人员请假前在自己的 `people/<id>.md` 加 `out_of_office: true, until: <date>`；reporter 读到后自动把任务转给 backup

### 预防
- 请假前把 `out_of_office` 字段设好
- 关键任务 owner 不过度集中

---

## 8. 死信堆积

### 症状
- `executions.status=dead` 数量短时间内 > 5（默认阈值）
- bus 触发 `cron.adhoc` reason=`dead_letter_spike`

### 诊断
- reporter-agent 生成 ad-hoc 报告 → `reports/adhoc/<ts>-dead_letter_spike.md`
- 分析：集中在哪个 agent？哪个事件类型？哪个时间段？

### 恢复
1. 根据聚集模式定位根因（通常是某服务挂 / 某协议变更 / 某 PR 引入 bug）
2. 修复根因后 `agent-bus exec retry-dead` 批量重试
3. 确认恢复后更新 audit_log

### 预防
- 监控死信率趋势；超阈值告警先于堆积
- agent 产出时有"兜底路径"（即便失败也写部分 md，方便后续重试）

---

## 9. 订阅规则未命中

### 症状
- 某任务 state 变了但订阅 agent 没被唤醒

### 诊断
```sql
-- 查某事件有没有被路由到
SELECT e.id, e.type, e.ts, s.agent, s.match_count
FROM events e LEFT JOIN subscriptions_state s ON ...
WHERE e.id='evt_xxx';
```

- 对比 `subscriptions.yaml` 的 when 条件与事件 payload

### 恢复
1. 手动触发：`agent-bus route replay <event_id>`（指定 agent）
2. 修正 `subscriptions.yaml` 后热加载（bus 会 watch 文件变化）

### 预防
- 新增订阅后跑 `agent-bus subscriptions validate`
- 订阅变更后做烟雾测试（用 `agent-bus event emit --type=...` 模拟）

---

## 10. 集成测试环境

### 症状
- qa-agent 跑 `make integration-test` 失败，错误 "connection refused" / "database not found"

### 诊断
- 检查 `docker-compose.test.yml` 依赖是否已起
- 检查容器日志 `docker-compose logs <service>`

### 恢复
1. 起依赖：`docker-compose -f docker-compose.test.yml up -d`
2. 若某服务容器反复挂：看 resource limit（内存不足？）
3. 若 CI 环境问题：qa-agent 记 audit 并回问 devops-agent 检查 runner

### 预防
- 本地开发要求先跑一次完整集成测试
- CI runner 定期重置

---

## 11. 部署失败

### 症状
- devops-agent 执行 `make deploy` 返回非 0
- DEPLOY.md "冒烟测试"段标 FAIL

### 诊断
- 查 `kubectl get pods -n <env>`
- 查最新镜像是否成功 push（`docker manifest inspect <registry>/<image>:<tag>`）
- 查 `audit_log` 中 deploy 相关的 action

### 恢复
- 见 `agents/devops-agent-dan/memory/reference_runbook.md` 的"回滚"章节
- 简言之：回滚到上一个稳定 tag，观察 5 分钟确认恢复

### 预防
- CI 构建产物必须经 staging 冒烟才走到 prod
- 定期做 rollback 演练（确保回滚路径仍可用）

---

## 通用调试命令

```bash
# 查 bus 状态
agent-bus status

# 查某 agent 的历史
sqlite3 .agent-bus/agent-bus.db "SELECT * FROM executions WHERE agent='pm-agent-alice' ORDER BY started_at DESC LIMIT 10;"

# 查某任务的全部审计
sqlite3 .agent-bus/agent-bus.db "SELECT ts, actor, action, detail FROM audit_log WHERE target LIKE 'T-001%' ORDER BY ts;"

# 重放某事件
agent-bus route replay <event_id>

# 强制唤醒某 agent（调试用）
agent-bus agent invoke <agent-id> --event-type=<type> --task=<task-id>

# 导出某日审计日志
agent-bus audit export --date=2026-04-16 > logs/audit-2026-04-16.md
```

---

## 升级矩阵

| 严重度 | 条件 | 升级到 |
|--------|------|--------|
| P0 | 生产服务不可用 | 立即手机通知 project_owner + on_call |
| P1 | 某 agent 全挂 / 死信 > 20 | bot 告警 + reporter 置顶 |
| P2 | 偶发失败 / 单个任务卡住 | audit_log + 日报 |
| P3 | 体验问题（卡片格式异常等） | 季度性收集改进 |
