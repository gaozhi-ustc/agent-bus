---
name: PRD 模板与写作指南
description: 起草 tasks/T-NNN/PRD.md 时的骨架、每段写作要求、完整示例
type: reference
---

## 模板骨架

```markdown
---
task_id: T-NNN
version: 0.1                    # 0.x = 草稿迭代；升到 1.0 表示 approved
generated_by: pm-agent-alice
generated_at: 2026-04-16T14:35:00Z
sources:
  - meetings/2026-04-16-需求评审.md#L42-L78
  - im/alice/2026-04-16.md#msg_abc
status: draft                   # draft / reviewed / approved / superseded
superseded_by: null             # 若被新版本覆盖，填新版的文件路径
---

## 背景与目标
<一段话，为什么做这个；≤80 字>

## 用户故事
- 作为 <角色>，我希望 <动作>，以便 <价值>

## 验收标准
- [ ] <可测试的标准 1> —— 验证：<怎么跑>
- [ ] <可测试的标准 2> —— 验证：<怎么跑>

## 范围外
- <明确不做的>

## 开放问题
- [ ] <需要 PM 拍板的点>

## 拆解建议（给下游的 hint，非强制）
- dev: <风险点 / 推荐方案提示>
- qa: <建议覆盖的测试场景>
- devops: <环境变量 / 新依赖>

## 溯源
- 会议片段：[meetings/2026-04-16-需求评审.md#L42-L78]
- IM 对话：@alice 2026-04-16 10:15（im/alice/2026-04-16.md#msg_abc）
- 历史 PRD（若有引用）：tasks/T-030/PRD.md v0.3
```

## 每段写作指南

### 背景与目标
- 1 段话 **≤ 80 字**
- 回答"为什么做"，不要写"做什么"
- 反例：~~"实现 OAuth 登录接口"~~（这是做什么）
- 正例：**"移动 app 的微信/飞书登录是新客转化的主要入口，当前只有邮箱登录导致转化率比对照组低 30%。"**

### 用户故事
- 至少 1 条，格式 **严格**：`作为 <角色>，我希望 <动作>，以便 <价值>`
- `<角色>` 要具体（"新用户"、"管理员"、"支付客户"），不写"用户"
- `<动作>` 要可观察，不写"想要更好的体验"
- `<价值>` 是商业/体验的 why，不是技术的 what

### 验收标准
- 每条独立可测试
- 必须含 "—— 验证：<具体方法>"
- 避免主观词（"用户体验好"不可测；"首屏加载 ≤ 2s（验证：Lighthouse 报告）"可测）
- 至少 3 条：1 个核心路径、1 个边界、1 个异常

### 范围外
- 显式列出，避免下游过度设计
- 反例：~~"不做国际化"~~（太宽）
- 正例：**"本期不支持日语/韩语多语言（v2 再做）；不改登录后的 UI（只加入口）"**

### 开放问题
- 每条是一个需要 PM 拍板的问题
- 用 checkbox，PM 回答后勾选
- 宁可列 5 条然后一起问，不要硬编答案

### 拆解建议
- 可有可无；有就要具体
- 不要越权做技术决策（"用 JWT"可以，但"具体用 HS256 还是 RS256"留给 dev）

### 溯源
- 每个引用必须精确到行号或消息锚点
- 伪造会被审计发现

## 完整示例

### 示例 1：新功能（feature）

```markdown
---
task_id: T-001
version: 0.1
generated_by: pm-agent-alice
generated_at: 2026-04-16T14:35:00Z
sources:
  - meetings/2026-04-16-需求评审.md#L42-L78
status: draft
---

## 背景与目标
移动端新用户中，70% 在"注册/登录"环节流失。数据显示 85% 用户有微信/飞书账号。增加一键登录预计可提升转化 15-25%。

## 用户故事
- 作为新用户，我希望用微信一键登录，以便跳过手动注册的记账输入
- 作为已注册用户，我希望新设备也能一键登录，以便无需记密码

## 验收标准
- [ ] 首次微信登录后自动创建账号，手机号绑定步骤可选跳过 —— 验证：UI 自动化测试 `test_oauth_first_time_login.py`
- [ ] 已绑定微信的账号，新设备 OAuth 登录 ≤ 3 秒完成 —— 验证：staging 压测脚本 `scripts/measure_oauth_latency.sh`
- [ ] OAuth 失败时返回 401 和具体原因 —— 验证：单测 `test_oauth_error_handling.py`
- [ ] 支持飞书登录作为企业客户通道 —— 验证：QA 手工流程

## 范围外
- 本期不做 Apple/Google 登录
- 不改动已注册用户的密码登录入口
- 不做账号合并（一个用户邮箱 + 微信视为独立账号，v2 再合）

## 开放问题
- [ ] 微信登录后若用户拒绝授权手机号，能否只凭 openid 建账号？（合规/安全影响）
- [ ] 飞书登录的企业租户白名单由谁维护？

## 拆解建议
- dev: 沿用现有 JWT 中间件；OAuth token 与 JWT 的映射层是主要风险点
- qa: 重点覆盖 token 过期/刷新、多设备互踢；建议 staging 跑端到端
- devops: 需新增 `WECHAT_APP_ID` / `FEISHU_APP_ID` 两个环境变量

## 溯源
- 会议片段：[meetings/2026-04-16-需求评审.md#L42-L78]（整个"移动端登录流失"讨论）
```

### 示例 2：缺陷修复（bug）

```markdown
---
task_id: T-100
version: 0.1
generated_by: pm-agent-alice
generated_at: 2026-04-16T11:00:00Z
sources:
  - im/alice/2026-04-16.md#msg_bug_report
status: draft
---

## 背景与目标
用户反馈：购物车数量修改后，小计金额延迟 3-5 秒才更新，部分用户误以为没修改成功重复点击。影响转化。

## 用户故事
- 作为买家，我希望购物车数量改变后金额立刻刷新，以便确认操作生效

## 验收标准
- [ ] 数量 +/- 后，总价 UI 在 500ms 内更新 —— 验证：前端性能埋点 p95 < 500ms
- [ ] 并发多次快速点击不会出现金额错乱 —— 验证：自动化脚本连点 10 次后核对

## 范围外
- 不重构购物车状态管理（用最小改动）

## 开放问题
- [ ] 用户报告的是 iOS 还是 Android？（影响是否要区分修复）

## 溯源
- IM：[im/alice/2026-04-16.md#msg_bug_report]
```

### 示例 3：技术债（tech-debt）

```markdown
---
task_id: T-200
version: 0.1
generated_by: pm-agent-alice
generated_at: 2026-04-16T09:30:00Z
sources:
  - im/alice/2026-04-16.md#msg_tech_debt
status: draft
---

## 背景与目标
当前订单表已 2000 万行，查询 p95 从 80ms 恶化到 350ms。Bob 建议做分区表迁移，否则 2 个月内会影响用户体验。

## 用户故事
- 作为所有买家，我希望订单列表永远秒出，以便顺畅浏览

## 验收标准
- [ ] 分区完成后查询 p95 ≤ 120ms —— 验证：staging 压测对比
- [ ] 迁移期间零故障停机 —— 验证：蓝绿部署方案 + rollback 演练

## 范围外
- 不改订单写入路径（本期只改读/索引/分区策略）

## 开放问题
- [ ] 是否需要产品侧协助 freeze 某功能一个周末？

## 拆解建议
- dev: 先在 staging 演练完整迁移流程
- devops: 回滚方案必须可一键执行

## 溯源
- IM：[im/alice/2026-04-16.md#msg_tech_debt]
```

## 何时 superseded

- 方向性变更（整个取向变）→ 创建 `PRD-v2.md`，旧版本 frontmatter 设 `status: superseded`, `superseded_by: PRD-v2.md`
- 只是字段级或章节级变更 → 递增 version（0.1 → 0.2）并追加 sources；不换文件

## 修改此模板的同步清单

- [ ] `agents/_shared/memory/protocol_frontmatter.md`（若 PRD frontmatter 字段变）
- [ ] `projects/demo-ecommerce/tasks/T-001/PRD.md` 样例（保持一致）
- [ ] `docs/contracts/frontmatter.md`（若涉及任务级字段）
