---
name: 日报与周报模板
description: 生成 reports/daily/*.md 和 reports/weekly/*.md 的骨架
type: reference
---

## 日报模板

`reports/daily/YYYY-MM-DD.md`：

```markdown
---
date: YYYY-MM-DD
generated_by: reporter-agent
generated_at: <ts>
period_start: YYYY-MM-DD-1 17:00
period_end: YYYY-MM-DD 09:00
---

# 日报 · YYYY-MM-DD

## 需要行动的事项（置顶）

### 审批中
- 🔴 T-001 等 dan 批准生产上线（已等 <Xh>，过半 timeout）
- 🟡 T-043 等 alice 批准需求（已等 <Xh>）

### 阻塞中
- 🔴 T-044 阻塞 <Xh>（原因：<blocker 摘要>；待 <谁>）
- 🟡 T-100 阻塞 <Xh>

### 死信 / 异常
- 🔴 dev-agent-bob 执行 T-042 dead（第 3 次尝试失败，错误：<摘要>）

## 昨日动态

### 完成
- ✅ T-030 已上线（demo-ecommerce）

### 新增
- 🆕 T-043 客户导出功能（P1，owner=bob）
- 🆕 T-044 支付超时提示（P0，owner=bob）

### 流转
- T-001 dev-in-progress → ready-for-qa
- T-002 draft → requirement-review

## 按项目

### demo-ecommerce
- 在飞任务：<N>（阻塞 <M>）
- 昨日上线：<K>
- 当前里程碑：<从 README.md 的 milestone 字段>

## 按人

### alice（PM）
- 在飞任务：2（T-043, T-044）
- 待你审批：1（T-043 需求门）
- 回问你：0

### bob（dev）
- 在飞任务：3
- dev-in-progress：T-001
- blocked：T-044（在等你）
- 昨日产出：3 个 commit，1 个 PR 开

### carol（QA）
- 待你测试：T-001
- 昨日：测试 2 个任务

### dan（DevOps）
- 等你审批生产：T-001（🔴 过半 timeout）
- 昨日：部署 1 次（T-030）

## 指标概览

- Agent 总执行次数：<N>
- 成功率：<X>%
- 平均时长：<Xs>
- 告警：<M> 次推送

## 完整链接

- [所有任务看板](../projects/demo-ecommerce/board.md)
- [审计日志](../logs/audit-<date>.md)
```

## 周报模板

`reports/weekly/YYYY-WW.md`：

```markdown
---
week: YYYY-WW
generated_by: reporter-agent
generated_at: <ts>
period_start: YYYY-MM-DD (周一)
period_end: YYYY-MM-DD (周五)
---

# 周报 · YYYY-WW

## 摘要（一页纸）

- 本周上线：<N> 项
- 新增需求：<N> 项
- 当前在飞：<N> 项（其中阻塞 <M>）
- 人均吞吐：<平均每人完成 X 项/周>
- 告警事件：<M> 次

## 里程碑进度

| 项目 | 里程碑 | 目标 | 实际 | 风险 |
|------|-------|------|------|------|
| demo-ecommerce | <里程碑名> | <日期> | <N>% 完成 | 🟢/🟡/🔴 |

## 重点交付

### 本周上线
- ✅ T-030 XXX（demo-ecommerce，2026-04-14）
- ✅ T-029 YYY（demo-ecommerce，2026-04-16）

### 阻塞 > 3 天
- 🔴 T-044 支付超时（阻塞 5 天，待 alice）

## 趋势

- 本周 vs 上周：
  - 吞吐 +X%
  - 阻塞率 <比较>
  - 平均流转时长（draft → deployed）<比较>

## 人员负载

| 员工 | 本周完成 | 在飞 | 最多阻塞时长 |
|------|---------|------|-------------|
| alice | 8 | 3 | - |
| bob | 2 | 4 | 36h |
| carol | 5 | 2 | - |
| dan | 3 | 1 | - |

## 下周计划

按 due 字段扫下周到期：
- <N> 项（列出 ID + 标题 + owner + 截止日）

## 改进建议

（reporter 根据本周数据自动推断的观察，人读后决定是否采纳）
- <例：T-044 的阻塞时长异常，建议 Alice 拿出专门时间回澄清队列>

## 完整链接

- [本周变更的任务清单]
- [审计日志周报](../logs/week-YYYY-WW.md)
```

## 模板里的变量替换

| 占位 | 来源 |
|------|------|
| `<tsx>` | 当前时间 |
| `<N>/<M>/<K>` | 数字统计 |
| `<X>` | 简单数值 |
| `<任务 ID>` | 从 tasks/*.md 的 id |
| `<摘要>` | 从 md 的"## 摘要"段前 40 字 |
| `<里程碑名>` | 从 projects/<p>/README.md 的 milestone 字段 |

## 长度控制

- 日报正文 ≤ 1500 字（若超了用"查看完整"链接）
- 周报正文 ≤ 3000 字
- 推送卡片版本只保留"需要行动的事项"章（≤500 字）
