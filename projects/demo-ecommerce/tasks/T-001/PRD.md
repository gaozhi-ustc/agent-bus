---
task_id: T-001
version: 1.0
generated_by: pm-agent-alice
generated_at: 2026-04-16T10:40:00Z
sources:
  - meetings/.gitkeep
  - im/alice/2026-04-16.md#msg_oauth_discussion
status: approved
---

## 背景与目标

移动 app 新用户中 70% 在"注册/登录"环节流失。数据显示 85% 用户有微信或飞书账号。增加一键登录预计可提升新用户转化 15-25%，这是 Q2 的关键商业指标。

## 用户故事

- 作为**新用户**，我希望用微信一键登录，以便跳过手动注册过程
- 作为**已注册用户**，我希望新设备也能一键登录，以便无需记密码
- 作为**企业客户**，我希望用飞书账号登录，以便享受企业单点

## 验收标准

- [ ] 首次微信登录后自动创建账号，手机号绑定步骤可跳过 —— 验证：UI 自动化测试 `test_oauth_first_time_login.py`
- [ ] 已绑定账号新设备 OAuth 登录 ≤ 3 秒完成 —— 验证：staging 压测 `scripts/measure_oauth_latency.sh`
- [ ] OAuth 失败时返回 401 + 具体 code（沿用现有错误码约定） —— 验证：单测 `test_oauth_error_handling.py`
- [ ] 支持飞书作为企业客户通道 —— 验证：QA 手工流程文档 `qa/T-001-feishu-flow.md`

## 范围外

- 本期不做 Apple/Google 登录
- 不改动现有的邮箱密码登录入口
- 不做账号合并（一个用户的邮箱 + 微信视为独立账号，v2 再合并）

## 开放问题

_（经 Alice 确认，无开放问题；初版有 2 条已于 2026-04-16 11:00 前澄清完毕）_

## 拆解建议（给下游 agent 的 hint）

- **dev**: 沿用现有 JWT 中间件；OAuth token 与我们 JWT 的映射层是主要风险点。预计需改动 3-4 个文件。
- **qa**: 重点覆盖 token 过期/刷新、多设备互踢、异常网络下的降级；staging 端到端必须跑
- **devops**: 需新增环境变量 `WECHAT_APP_ID`、`WECHAT_APP_SECRET`、`FEISHU_APP_ID`、`FEISHU_APP_SECRET`；Vault 路径 `secret/apps/web/oauth/`

## 溯源

- 需求评审会议：`meetings/.gitkeep`（占位，原型示例；真实情况会是 `meetings/2026-04-16-需求评审.md`）
- IM 对话：[im/alice/2026-04-16.md#msg_oauth_discussion]（Alice 于 10:15 的补充说明）

## 版本历史

| 版本 | 日期 | 变更 |
|------|------|------|
| 0.1 | 2026-04-16 10:40 | 初版草稿（pm-agent-alice 自动生成） |
| 0.2 | 2026-04-16 10:55 | Alice 补 2 个澄清答案（企业通道、手机号绑定） |
| 1.0 | 2026-04-16 11:00 | Alice 批准，状态升为 approved |
