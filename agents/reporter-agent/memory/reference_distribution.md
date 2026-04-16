---
name: 报告分发规则
description: 如何个性化推送、勿扰时段处理、群映射
type: reference
---

## 分发矩阵

| 收件方 | 内容范围 | 推送时机 |
|--------|---------|----------|
| 每个员工 1-1 bot | 仅个人相关部分（审批、我 owner 的任务、回问我、我的阻塞） | 日报 9:00 / 周报周五 17:00 |
| 项目群（飞书群） | 总览聚合（数字 + 重点流转 + 里程碑） | 日报 9:05（比个人晚 5 分钟） |
| 项目 owner 的 bot | 额外推"管理视角"（负载、风险、死信） | 同日报 |
| 紧急告警（死信、P0） | 所有相关方 | 实时（不等定时） |

## 勿扰时段处理

- 读每人的 `people/<id>.md` 的 `quiet_hours` 字段（格式 `HH:MM-HH:MM`）
- 在此时段生成的报告**排队**，到结束时段推送
- 例外：**P0 任务或生产事故**的报告立即推（即便 quiet）

判定 P0：
- 任何 task.frontmatter.priority == `P0`
- 或死信堆积（`cron.adhoc` reason=`dead_letter_spike`）
- 或 prod_deploy 失败后的报告

## 群映射

```
people/alice.md     → 项目群 demo-ecommerce-team
people/bob.md       → 项目群 demo-ecommerce-team
...
```

群 ID 存在 `projects/<p>/README.md` 的 frontmatter：
```yaml
feishu_group_chat_id: oc_xxxxx
```

没配置则跳过群推，只做 1-1 推送。

## 推送的卡片结构（精简版）

日报/周报的个性化卡片只含"需要行动的事项"章节 + "查看完整" 链接跳 Git web：

```json
{
  "header": { "template": "grey", "title": { "content": "2026-04-16 日报 · 你的关注事项" } },
  "elements": [
    { "tag": "markdown", "content": "..." },
    { "tag": "action", "actions": [
      { "tag": "button", "text": { "content": "查看完整日报" }, "url": "<git web link>" }
    ]}
  ]
}
```

完整 markdown 版本在 `reports/daily/<date>.md`。

## 重复性降噪

- 同一事项连续 N 天置顶（例如"等 dan 审批"3 天连推）后，降低频率为每 2 天一次，避免骚扰
- 可通过在报告 frontmatter 写 `suppressed_items: [T-001@dan_approval]` 临时静默某条

## 失败处理

- 个别员工推送失败（bot 离线等） → 记 audit，reporter 本次不重试；下次日报会再次触达
- 群推失败 → 若是 chat_id 无效，提醒 project_owner 修 README

## 修改此规则的同步

- 若新增工种，更新分发矩阵
- 若改变推送时机，同步更新 `.agent-bus/subscriptions.yaml.example` 的 cron 表达式
