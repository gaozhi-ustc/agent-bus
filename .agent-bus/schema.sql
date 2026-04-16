-- agent-bus 元数据库 schema
-- SQLite 建表脚本；agent-bus 启动时 `sqlite3 agent-bus.db < schema.sql` 初始化
-- 数据库文件：.agent-bus/agent-bus.db（已在 .gitignore）

-- =============================================================
-- executions: 每次 agent 唤醒→退出的一条记录
-- =============================================================
CREATE TABLE IF NOT EXISTS executions (
    id TEXT PRIMARY KEY,                -- exec_<ULID>
    event_id TEXT NOT NULL,             -- 触发此次执行的 event id
    agent TEXT NOT NULL,                -- agent id（pm-agent-alice 等）
    task_id TEXT,                       -- 关联任务 id，跨任务用 'multi'
    started_at TEXT NOT NULL,           -- ISO8601 UTC
    finished_at TEXT,                   -- NULL 表示进行中
    status TEXT NOT NULL,               -- queued | running | succeeded | failed | dead
    attempt INTEGER DEFAULT 1,          -- 第几次尝试（失败重试时 +1）
    result_summary TEXT,                -- agent 回传的一句话（取自 commit summary）
    git_commit TEXT,                    -- 产生的 commit hash（若有）
    error TEXT                          -- failed/dead 时的错误详情
);

-- 查询优化：按事件 id 查（幂等检查）
CREATE INDEX IF NOT EXISTS idx_executions_event ON executions(event_id);
-- 按 agent + status 查（bus status CLI）
CREATE INDEX IF NOT EXISTS idx_executions_agent_status ON executions(agent, status);
-- 按任务 id 查（某任务的所有执行历史）
CREATE INDEX IF NOT EXISTS idx_executions_task ON executions(task_id);

-- =============================================================
-- approvals: 审批门状态（与 md frontmatter.approvals 合流）
-- =============================================================
CREATE TABLE IF NOT EXISTS approvals (
    task_id TEXT NOT NULL,              -- T-NNN
    gate TEXT NOT NULL,                 -- requirement | prod_deploy 等
    decided_by TEXT,                    -- 审批人 id（pending 时为 NULL）
    decision TEXT NOT NULL,             -- pending | approved | rejected
    decided_at TEXT,                    -- ISO8601 UTC
    reason TEXT,                        -- 驳回理由，或扩展备注
    PRIMARY KEY (task_id, gate)
);

-- =============================================================
-- audit_log: 审计日志（按日另导出到 logs/audit-YYYY-MM-DD.md）
-- =============================================================
CREATE TABLE IF NOT EXISTS audit_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ts TEXT NOT NULL,                   -- ISO8601 UTC
    actor TEXT NOT NULL,                -- agent id | 员工 id | 'system' | 'bus'
    action TEXT NOT NULL,               -- wrote_file | changed_state | approved | rejected | notified | rate_limited | error
    target TEXT,                        -- 目标（文件路径 | 任务 id | agent id | 资源）
    event_id TEXT,                      -- 关联事件
    detail TEXT                         -- JSON 字符串或自由文本
);

-- 常查：按日期范围查审计（归档/合规）
CREATE INDEX IF NOT EXISTS idx_audit_ts ON audit_log(ts);
-- 按 actor 查（谁做了什么）
CREATE INDEX IF NOT EXISTS idx_audit_actor ON audit_log(actor);
-- 按目标查（某任务的所有操作）
CREATE INDEX IF NOT EXISTS idx_audit_target ON audit_log(target);

-- =============================================================
-- events: 事件流水（保留 30 天供重放/调试）
-- =============================================================
CREATE TABLE IF NOT EXISTS events (
    id TEXT PRIMARY KEY,                -- evt_<ULID> 或 sys-<ts>
    ts TEXT NOT NULL,                   -- ISO8601 UTC
    type TEXT NOT NULL,                 -- im.message | minutes.ready | file.changed | task.state_changed | task.clarification_needed | task.clarification_resolved | task.rework_requested | cron.tick
    source TEXT NOT NULL,               -- feishu | git | scheduler | bus
    project TEXT,                       -- 项目 slug（可为 NULL，如 cron.tick）
    payload_json TEXT                   -- 原始负载 JSON
);

CREATE INDEX IF NOT EXISTS idx_events_type_ts ON events(type, ts);
CREATE INDEX IF NOT EXISTS idx_events_project_ts ON events(project, ts);

-- =============================================================
-- subscriptions_state: 订阅匹配的缓存（subscriptions.yaml 热加载后重建）
-- =============================================================
CREATE TABLE IF NOT EXISTS subscriptions_state (
    agent TEXT NOT NULL,
    when_index INTEGER NOT NULL,        -- 该 agent 的 when 数组下标
    last_match_event_id TEXT,           -- 最近一次命中
    last_match_ts TEXT,
    match_count INTEGER DEFAULT 0,
    PRIMARY KEY (agent, when_index)
);

-- =============================================================
-- 常用查询样例（注释形式，执行时拷贝到 sqlite3 shell）
-- =============================================================

-- 最近 24h 的死信（需要人工关注）
-- SELECT id, agent, task_id, error FROM executions
--   WHERE status='dead' AND started_at > datetime('now','-1 day')
--   ORDER BY started_at DESC;

-- 某任务的全部执行历史
-- SELECT id, agent, status, started_at, result_summary
--   FROM executions WHERE task_id='T-001' ORDER BY started_at;

-- 等待审批的任务（仅看表，md 是权威源）
-- SELECT task_id, gate, decided_at FROM approvals
--   WHERE decision='pending';

-- 某员工今日操作（审计）
-- SELECT ts, action, target FROM audit_log
--   WHERE actor='alice' AND ts > date('now') ORDER BY ts;

-- 订阅命中统计（调优订阅规则时参考）
-- SELECT agent, when_index, match_count FROM subscriptions_state
--   ORDER BY match_count DESC;
