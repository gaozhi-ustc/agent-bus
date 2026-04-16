---
name: 用户文档结构与分类
description: docs/ 下用户可见文档的分类、目录约定、章节规则
type: reference
---

## 总体分类

```
docs/
├── user-guide/          # 面向终端用户的操作指南
├── api/                 # API 参考（给集成方/开发者）
├── release-notes/       # 版本发布说明
├── troubleshooting/     # 故障排查、FAQ
├── contracts/           # 内部契约（本 agent 不写）
├── runbooks/            # 运维手册（本 agent 不写）
└── superpowers/         # spec/plan（本 agent 不写）
```

## user-guide/

面向：终端用户、产品运营人员。
目录组织：按用户视角的功能模块：
```
user-guide/
├── getting-started.md   # 新手引导，10 分钟走完
├── account/             # 注册、登录、资料
├── orders/              # 下单、查看、取消
├── payment/             # 支付、退款
└── settings/            # 偏好、通知
```

**章节规则**（每个 .md 文件）：
- 顶部 1 段概述（这篇讲什么）
- 按"用户想达成的目标"组织（不按功能组织）
- 每步用编号列表 + 截图（若需要）
- 结尾"常见问题"小节（链到 troubleshooting/）

## api/

面向：集成方、外部开发者、我们自己的前端。
目录组织：按资源（REST）或服务（gRPC）：
```
api/
├── README.md            # API 总览 + 鉴权 + 限流
├── orders.md            # /orders/* 端点
├── users.md
└── webhooks.md          # 我们对外的 webhook 规范
```

**章节规则**：
- 每端点必有：路径、方法、鉴权、参数、响应、错误码、示例
- 示例用 `curl` 或者 SDK 代码片段
- 破坏性变更：在端点顶部加 `**Changed in v<N>**` 标注

## release-notes/

目录组织：按日期命名：
```
release-notes/
├── 2026-04-16-T-001.md
└── 2026-04-20-T-043.md
```

**模板**：
```markdown
---
date: YYYY-MM-DD
tasks: [T-001]
version: v1.3.0
---

## 新功能
- ...

## 改进
- ...

## Breaking Changes
- ...（若有）

## 修复
- ...
```

## troubleshooting/

目录组织：按问题类型：
```
troubleshooting/
├── login-issues.md
├── payment-failures.md
└── api-errors.md
```

**章节规则**：
- 每个"问题"是一个二级标题：`## 登录时提示 XXX`
- 下面是：原因、排查步骤、解决方法
- 结尾引导"如果仍未解决，联系 support@..."

## 新建文档何时可以做

- 现有 `docs/<cat>/` 下**没有**相关文件 → 可以新建
- 但先考虑：能不能塞进已有章节？能不能和相邻文件合并？（少而精）
- 新建必须在 `<cat>/README.md`（若存在）的导航里登记

## 修改此文档的触发

本 memory 变更场景：docs/ 下的目录结构重组；新增一个分类。
