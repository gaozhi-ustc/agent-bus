# 契约 · 指令块与回问块协议

**权威定义：** agent 识别 markdown 中"可机读块"的唯一规则。人类自由讨论段落永远不会触发 agent。

## 三类块

### 1. 交办块（agent 的入口）

```markdown
## 🤖 【交办给 <agent-type>】
<块内内容>
```

- 标题必须严格匹配正则：`^## 🤖 【交办给 (pm|dev|qa|devops|docs|reporter)-agent】$`
- `<agent-type>` 的合法值：`pm-agent` / `dev-agent` / `qa-agent` / `devops-agent` / `docs-agent` / `reporter-agent`
- 块内允许的元素：
  - 无序/有序列表
  - checkbox 列表（`- [ ]` / `- [x]`）
  - 纯文本段落
  - 文件/锚点引用（`[PRD 第 2 节](PRD.md#sec-2)`）
  - 代码块（仅作示例参考）
- **不允许**：嵌套的二级标题、HTML 标签、图片

agent 读到此块时视为"需要我执行的任务"。

### 2. 回问块（agent 之间的异步询问）

```markdown
## ⚠️ 【回问 <agent-type>】
### 问题
<问题内容>

### 上下文 / 已知
<描述已有信息、尝试过的假设>
```

- 标题正则：`^## ⚠️ 【回问 (pm|dev|qa|devops|docs|reporter)-agent】$`
- 必须含 `### 问题` 和 `### 上下文 / 已知` 两个三级小节
- 在哪个 md 里写，回问就定位到那条任务（bus 通过文件路径解析 `tasks/T-NNN/*.md` → 取 T-NNN）
- bus 识别到此块后合成 `task.clarification_needed` 事件并路由到 `<agent-type>` 对应的 agent
- 被回问的 agent 必须更新答案 → 原 md 追加 `### 回答 · <agent-id> · <ts>` 小节，**但不删除回问块**（保留历史）

### 3. 执行记录块（agent 产出的签名）

```markdown
## ✅ 执行记录 · <agent-id> · <ISO8601-UTC>
<正文>
```

- 标题正则：`^## ✅ 执行记录 · [a-z0-9-]+ · \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$`
- 必须追加到对应交办块的**下方**；禁止修改交办块本身
- 每个 agent 每次执行至少输出一个执行记录块；多次追加形成历史
- 正文建议结构：
  - "做了什么"（3-5 条 bullets）
  - "产出文件"（列出本次新增/修改的 md）
  - `suggest_next_state: <状态>`（若涉及状态流转）
  - `blockers:`（若遇阻未完成）

## 扫描规则（agent 实现必须遵循）

1. 使用严格标题正则匹配，不做模糊
2. 块边界 = 从匹配标题行起，到下一个 `^## ` 或 EOF
3. 每种块可在同一文件出现多次（多个交办、多个回问、多个执行记录），彼此独立
4. 人类自由讨论的段落（标题不匹配正则）永远忽略
5. 块内嵌套的同级 `##` 标题会终止当前块——**块内只能有三级及以下标题**

## 正例（应识别）

### 正例 1：标准交办

```markdown
## 🤖 【交办给 dev-agent】
- [ ] 实现登录接口
```

### 正例 2：带结构化上下文的回问

```markdown
## ⚠️ 【回问 pm-agent】
### 问题
PRD 第 2.3 节没说错误码策略——沿用 401 还是新增？

### 上下文 / 已知
- 其他接口统一返回 401
- 但 OAuth 规范建议 invalid_grant 用 400
```

### 正例 3：执行记录带状态建议

```markdown
## ✅ 执行记录 · dev-agent-bob · 2026-04-16T15:36:00Z
- 创建分支 feat/T-001-oauth
- 实现 /oauth/login 端点（JWT 沿用）
- 单测通过（覆盖率 87%）
- PR：https://git/example/pull/42
- suggest_next_state: ready-for-qa
```

## 反例（不应识别）

### 反例 1：缺少 emoji

```markdown
## 【交办给 dev-agent】
```
→ 不匹配（缺 🤖）。**不触发任何 agent**。

### 反例 2：agent 类型不在白名单

```markdown
## 🤖 【交办给 marketing-agent】
```
→ `marketing-agent` 非合法值。**不触发**。

### 反例 3：标题中夹杂额外字符

```markdown
## 🤖 【交办给 dev-agent - 请尽快】
```
→ 标题含额外后缀。**不触发**。紧急性用 frontmatter `priority: P0` 表达，不混入标题。

### 反例 4：正文里用了关键字但不是标题

```markdown
讨论：我们是不是应该交办给 dev-agent 处理这个？
```
→ 不是二级标题。**不触发**。纯讨论。

## 修改此契约的同步清单

- [ ] `agents/_shared/memory/protocol_command_block.md`（快速参考副本）
- [ ] `docs/runbooks/event-types.md`（task.clarification_needed 合成规则）
- [ ] 所有 agent 的 `CLAUDE.md`（"如何扫描"章节）
