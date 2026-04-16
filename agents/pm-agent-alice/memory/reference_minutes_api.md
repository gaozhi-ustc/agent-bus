---
name: 飞书妙记 API 参考
description: 拉取会议转写、事件订阅、错误处理的操作手册
type: reference
---

**注：** 具体端点/字段以飞书开放平台官方文档为权威（https://open.feishu.cn）。本文档是 agent 执行视角的速查。

## 鉴权

- 应用类型：自建应用
- 凭证：`APP_ID` + `APP_SECRET`（存在 bus 的 env/secrets，不在本仓库）
- Token 获取：`POST /auth/v3/tenant_access_token/internal/`
  - 结果 `tenant_access_token` 缓存 2 小时
  - 每次 API 调用 `Authorization: Bearer <tenant_access_token>`

## 关键端点

### 事件订阅（webhook 入站）
- **订阅路径**：`vc.meeting.meeting_ended_v1`
- 推送到 bus 的 webhook 地址：`POST /webhook/feishu/event`
- 负载关键字段：
  ```json
  {
    "event_id": "xxx",
    "event_type": "vc.meeting.meeting_ended_v1",
    "meeting": {
      "id": "<meeting_id>",
      "topic": "<会议标题>",
      "start_time": "<unix_ts>",
      "end_time": "<unix_ts>",
      "participants": [{"id":"ou_xxx","name":"Alice"}, ...],
      "minutes_id": "<minutes_token>"         // 关键：用于拉取妙记
    }
  }
  ```

### 查询妙记状态
- **端点**：`GET /open-apis/minutes/v1/minutes/{minutes_token}`
- 响应关键字段：
  ```json
  {
    "code": 0,
    "data": {
      "minutes": {
        "token": "xxx",
        "status": "ready | processing | failed",
        "url": "https://xxx.feishu.cn/minutes/xxx",
        "duration_ms": 3600000
      }
    }
  }
  ```
- `status=processing` 时 bus 会轮询（30 秒间隔，最多 30 分钟）

### 拉取转写文字稿
- **端点**：`GET /open-apis/minutes/v1/minutes/{minutes_token}/transcript`
- 参数：
  - `format=text`（纯文本，按发言人）
  - `format=detailed`（带时间戳）
  - `format=markdown`（推荐，bus 直接落盘）
- 响应：
  ```json
  {
    "code": 0,
    "data": {
      "transcript": {
        "content": "<string>",              // 按 format 决定
        "participants": ["ou_xxx", ...],
        "sentences": [                       // 若 format=detailed
          {"speaker":"ou_xxx","start_ms":1200,"end_ms":2500,"text":"..."},
          ...
        ]
      }
    }
  }
  ```

### 拉取 AI 摘要
- **端点**：`GET /open-apis/minutes/v1/minutes/{minutes_token}/summary`
- 响应含：整体摘要、关键决议、待办列表
- **建议**：优先读 AI 摘要作为需求发现的种子；若发现遗漏，再下潜到原始 transcript

## bus 落盘格式

bus 拿到 transcript 后自动生成 `projects/<project>/meetings/YYYY-MM-DD-<标题>.md`：

```markdown
---
minutes_id: <token>
source: feishu_minutes
meeting_title: <标题>
start: 2026-04-16T14:00:00Z
end: 2026-04-16T15:30:00Z
duration_seconds: 5400
participants: [alice, bob, carol, dan]
project: demo-ecommerce
synced_at: 2026-04-16T15:04:00Z
---

## AI 摘要
<从 /summary 端点得到>

## 关键决议
- <决议 1>
- <决议 2>

## 待办事项
- [ ] <行动项>

## 转写正文
<a id="L42"/>**Alice [14:02:10]**：客户要加导出功能...
<a id="L43"/>**Bob [14:02:25]**：需要支持哪些格式？
...
```

**锚点约定**：每行前加 `<a id="L<行号>"/>`，我在 PRD sources 里按行号引用时能精确定位。

## 错误码与处理

| code | 含义 | 处理 |
|------|------|------|
| 0 | 成功 | - |
| 99991663 | token 无效/过期 | bus 自动刷新 token 重试 1 次 |
| 11403 | minutes 不存在或无权限 | 记 audit_log + 通知 owner（人类介入） |
| 11404 | 妙记尚未就绪 | 继续轮询，不是错误 |
| 11405 | 格式不支持 | 降级到 format=text 重试 |
| 99991400 | 参数错误 | 标 dead + 记详细 payload 到 executions.error |
| rate_limit (429) | 频率超限 | 指数退避，最多 3 次 |

## 我的行为

- **不直接调 API**：bus 完成 webhook 接收和 API 调用；我只从 md 文件读转写
- **锚点查找**：在 meetings md 里用 `<a id="L<n>"/>` 定位具体发言；PRD sources 引用时写 `meetings/XX.md#L42`
- **遇到 transcript 残缺**：在 PRD 的开放问题里列出（比如"妙记第 15-20 分钟未转写，需 Alice 补"）
