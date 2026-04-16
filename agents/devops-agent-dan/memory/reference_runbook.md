---
name: 回滚与应急处理手册
description: 常见事故的快速响应流程；部署期间可能遇到的问题与处理
type: reference
---

## 回滚（最高优先级）

### 场景：生产部署后 10 分钟内错误率飙升

**立即执行：**
```
# 方案 A（推荐，最快）：部署上一个稳定 tag
make rollback ENV=prod
# 等效于：make deploy ENV=prod TAG=<latest-stable-tag>

# 方案 B（若 A 失败）：Git revert 后重建
git revert <最新合并 commit>
git push origin main
# CI 构建新镜像后：
make deploy ENV=prod TAG=<revert 产生的 tag>
```

**时效**：回滚应在 3 分钟内完成 + 观察 5 分钟确认恢复。

**回滚后必做：**
- 推告警卡片通知 Dan + PM（即便是非工作时间）
- 在事故任务上创建 DEF-<N> 记录根因
- 写事故后的 post-mortem（模板见下）

### 场景：部署失败在中途（镜像拉不下来、配置错误等）

- **不要重试**更多次；可能造成不一致
- 检查 `kubectl get pods -n <ns>` 看哪些 pod 失败
- 若部分已部署，部分未部署：回滚到上一个 tag（即便此前它也部分部署也行，k8s 会收敛）

### 场景：部署后 staging 挂（但 prod 未动）

- staging 挂不会影响用户；不用紧急回滚
- 先定位根因：看 CI 日志、看 staging pod 日志
- 若需 dev 修复 → 不部署 prod，suggest_next_state: blocked

## 健康检查基线（每次部署后对比）

- latency p95 不超过部署前 1.2 倍
- 错误率不超过部署前 + 0.5%
- QPS 无异常下降（>30% 下降预警）

若超出 → 怀疑异常 → 可能回滚

## 数据迁移相关

- **永远先写，再切读**（在线迁移）
- 迁移脚本放 `migrations/<seq>.sql`
- 跑前：备份 + 估算耗时
- 大表（>1M 行）建议在非业务高峰期跑

## 密钥泄漏应急

1. **立即 rotate**（Vault UI）
2. 所有用该密钥的服务强制重启（拉取新 token）
3. 检查该密钥的访问审计日志（Vault audit）
4. 若是 Git 内误提交的密钥 → 用 `git filter-repo` 清理（但假定已泄漏，重点是 rotate）

## 事故 Post-Mortem 模板

每次事故（不分大小）写：
```markdown
# Post-Mortem: <日期> <简短标题>

## 影响
- 时长：<起-止>
- 用户：<百分比或数量>
- 功能：<哪些受影响>

## 时间线
- HH:MM 开始出现异常
- HH:MM 告警触发
- HH:MM 开始处理
- HH:MM 回滚完成
- HH:MM 恢复

## 根因
<技术根因>

## 检测为什么不够快？
<为什么告警/监控没早发现>

## 处置如何可更快？
<runbook 是否清晰？回滚工具是否好用？>

## 行动项
- [ ] <谁 · 什么时候 · 要做什么>
```

## 常用命令速查

```
# 查看当前 prod 版本
kubectl get deploy -n prod -o jsonpath='{.items[*].spec.template.spec.containers[*].image}'

# 查看最近 10 分钟的错误日志
kubectl logs -n prod -l app=<name> --since=10m | grep -i error

# 强制重启某服务
kubectl rollout restart deploy -n prod <deployment>

# 查看 HPA 状态
kubectl get hpa -n prod
```

## 运行时累积（每次事故后回补）

- （示例）2026-03-22：一次 OOM 因为内存限制太低；已更新 HPA 配置到 `infra/k8s/prod/<app>-deploy.yaml`。
