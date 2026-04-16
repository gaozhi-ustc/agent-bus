---
name: 任务 frontmatter 协议
description: tasks/T-*.md 的 frontmatter 必填/可选字段、artifacts/approvals 子 schema、边界规则
type: reference
---

**权威位置：** `docs/contracts/frontmatter.md`（完整字段表、非法案例、完整样例）。

## 执行者快速参考

### 必填 7 字段
`id / title / type / state / owner_human / priority / created`

### artifacts 子键（只能这 4 个，不合法就用 null）
```yaml
artifacts: { prd: <path|null>, dev: <path|null>, qa: <path|null>, deploy: <path|null> }
```

### approvals 取值格式
```
pending
approved-by-<user>@<ISO8601-UTC>
rejected-by-<user>@<ISO8601-UTC>
```
`<user>` 必须等于 `people/<user>.md` 的 frontmatter id。

### 最容易犯的错
1. `id` 与文件名不匹配（`T-001.md` 里写 `id: T-1`）
2. 改 `artifacts.prd` 指向不存在的文件而不同步创建
3. 手写 `approvals.<gate>: approved-by-你` 绕过 bot（允许但必须附对应的 commit 签名）
4. 删除 `owner_human` 字段（订阅路由就失败了）

### 修改 md 前必做
- 读一遍当前 frontmatter
- 确认你要改的字段在你的 `scope` 允许范围内
- **`state` 字段绝不要手动改**——用 commit 里的 `suggest_next_state: <X>` 让 bus 改
