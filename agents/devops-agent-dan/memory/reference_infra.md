---
name: 基础设施与部署环境
description: 环境列表、部署入口、监控面板、密钥管理的权威位置
type: reference
---

## 环境

| 环境 | 用途 | URL 约定 | 数据 |
|------|------|---------|------|
| dev | 开发者本地 | localhost:* | 假数据（seed 脚本） |
| staging | 集成、回归、冒烟 | https://staging.example.com | 脱敏的 prod 快照（每周刷新） |
| prod | 生产 | https://example.com | 真实用户数据 |

各环境的配置文件：
- `infra/envs/dev.yaml`
- `infra/envs/staging.yaml`
- `infra/envs/prod.yaml`

**敏感值**（DB 密码、API token）不在 Git，走 secret manager（见下）。

## 部署入口

统一命令：`make deploy ENV=<env> TAG=<tag>`

内部实现：
- Kubernetes：`kubectl apply -f infra/k8s/<env>/` + `helm upgrade`
- 或者 docker-compose（若某服务还没上 k8s）：`docker-compose -f infra/compose/<env>.yml up -d`

**部署前置检查**（`make deploy-preflight ENV=<env>`）：
- 镜像已 push 到 registry
- 配置文件 lint 通过
- 目标环境健康（不是正在故障期）

**部署后验收**（`make deploy-verify ENV=<env>`）：
- 健康检查端点响应
- 关键业务路径冒烟
- 指标基线与部署前可比

## 监控面板

| 面板 | URL | 看什么 |
|------|-----|-------|
| service-health | https://grafana.internal/d/service-health | latency p50/p95/p99、QPS、错误率 |
| db-health | https://grafana.internal/d/db-health | 连接池、慢查询、锁等待 |
| release-tracker | https://grafana.internal/d/release | 按 tag 看各环境当前版本 |
| cost | https://grafana.internal/d/cost | 资源消耗（用于发现异常活跃） |
| alerts | https://alertmanager.internal | 当前触发的告警 |

**oncall 面板**：service-health + alerts 是常开的两个

## 密钥 / 配置管理

- **密钥**：Vault（内部），路径约定 `secret/apps/<app>/<env>/`
- **配置**：ConfigMap（k8s） + `infra/envs/<env>.yaml`（非敏感）
- **变更**：配置变更 = Git PR + review；密钥变更 = Vault UI 操作 + audit log

**agent 权限**：devops-agent 对 `infra/**` 的 Git 有写权限；对 Vault 只有**读**权（且只能读当前项目的密钥），修改密钥要 Dan 亲自操作。

## CI/CD

- Git push 到 feature 分支 → PR CI 跑（lint/test/build/image push）
- 合并到 main → 自动构建 candidate 镜像
- 打 tag `v<date>-T-<id>` → 触发部署流水线（staging 自动，prod 需人工 approve）

## 扩展新环境的步骤

1. 在 `infra/envs/` 新建 yaml
2. 在 `infra/k8s/<env>/` 新建 kustomize overlay
3. 跑 `make provision ENV=<new>` 建基础设施
4. 更新本文件"环境"表

## 历史决策（运行时累积）

- （示例）2026-01-15：staging 改为每周一 03:00 从 prod 刷新快照。Why: 原来只刷月度导致测试数据太旧。
