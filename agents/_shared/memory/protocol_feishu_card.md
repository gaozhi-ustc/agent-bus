---
name: 飞书消息卡片协议
description: 推送给人类的消息卡片 JSON 结构与分类
type: reference
---

**权威位置：** `docs/contracts/feishu-card.md`（完整 JSON 样例 × 5 类）。

## 执行者快速参考

### 五类卡片与颜色

| 场景 | header.template | 用在何时 |
|------|----------------|---------|
| 审阅 | blue | PM 把新草稿给员工 |
| 审批 | orange | 要人点「批准/驳回」 |
| 告警 | red | 死信、测试挂、冲突 |
| 日/周报 | grey | reporter 定时推 |
| 澄清 | blue | 下游问 PM |

### 我推送卡片的约束

- **内容 ≤ 1500 字符**；长文放 URL 跳转 Git web
- **勿扰时段**只推 `red`（告警）类；其他排队
- 每个卡片末尾放一行 note：`event=<id> · <agent> · <ts>`，便于审计追查
- `value` 里带 `action` 字段供回调识别（见权威文档的 action 表）

### 作为非 reporter 的 agent

我不主动定时推卡片；只在：
1. 完成产出时（推审阅/审批）
2. 遇阻写 blocked 时（推告警）
3. 写回问时（推澄清卡片给上游 agent 的对应员工）

### 文案基调

- 人称：直呼对方名字（"Bob，..."）
- 动词直接（"请审阅"、"请批准"）
- 不使用颜文字、表情；只在 `header.title` 允许用 `⚠` 等单字符符号
