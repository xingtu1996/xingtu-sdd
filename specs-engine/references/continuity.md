# SDD 连续性：断代续传 × 状态机（v2 新增）

> 何时读：跨会话/跨工具接续一个 spec、或要把 spec 交给另一个 agent 时。单个一次性任务不读本文件。
> 核心问题：大模型是概率性的、上下文会断。本层用**机器可读 state** 把"现在到哪了"从 prose 变成可机读事实。

## 一、state.json = 状态机事实源

每个 spec 目录一份 `state.json`（scaffold 落模板，`sdd touch` 更新）。它不是新文档，是 `00_README` 状态行的**机读版**——README emoji 是给人看的，state.json 是给脚本/续跑 agent 看的。

```
status:    pending | in_progress | blocked | done
stage:     analysis|requirements|design|tasks|validating|executing
stages:    每个阶段 done/updated/note
open_decisions:  待拍板（带默认值），decided=true 即已拍
hypotheses:     H-* 假设台账，open/confirmed/killed
tail:      一句话断点（"正在做 X，卡在 Y"）
```

**铁律**：execution-log 是 append-only 事实源；state.json 是它的**缓存视图**。冲突以 execution-log 为准——`sdd resume` 会同时 tail log 交叉核对。

## 二、续传协议（换 agent / 换会话时）

```
接手方第一步：
  sdd resume <spec_dir>
    → WHERE   上次到哪（tail）
    → PENDING 挂着哪些未拍板 D / 未结算 H
    → NEXT    第一个未完成 stage
  → 读 execution-log 尾部 8 行交叉核对（防 state 缓存过期）
```

- **不要**重新从零分析——state 说 design done 就别重写 design。
- **不要**凭记忆——open_decisions 里未 decided 的才问，已 decided 的直接用结论。
- state.json 缺失（老 spec）→ 降级：只读 execution-log 尾部，并明说"无状态机，靠日志"。

## 三、假设台账（H-* 跨会话结算）

- 侦察阶段把"用户口头假设"登记为 H-*，status=open。
- 每次验证后回写：confirmed（证据）/ killed（推翻理由）/ open（待验证）。
- 置 ✅ 前：所有 H-* 不得仍是 open——这是"模型不确定"的显式兜底。

## 四、与既有文件关系

| 文件 | 给谁看 | 角色 |
|---|---|---|
| state.json | 脚本/续跑 agent | 机读状态机（本文件） |
| 00_README 状态行 | 人 | 缓存视图，冲突以 log 为准 |
| execution-log.md | 人 + 脚本 | append-only 事实源 |
| open_decisions | 决策人 | 待拍板，带默认值 |

## 五、session 关联（v2.1 嵌入 SDD 引擎）

> spec ↔ Claude Code 会话双向可查：session 归档后仍能按 spec 找回。

### state.json 字段
```json
"session_ids": ["<claude session id>"],
"sessions": [
  {"id": "<session id>", "role": "main", "path": "~/.claude/projects/<project>/<id>.jsonl",
   "project": "-Users-...", "record": "memory/session-record-*.md", "updated": "YYYY-MM-DD HH:MM", "note": "..."}
],
"session_index": "references/会话索引_<主题>.md"
```

### 命令（sdd.sh）
- `sdd.sh session <spec_dir> [--id ID] [--path jsonl] [--record memory文件] [--role main|related] [--note "..."] [--index 会话索引.md]`
  - 默认取环境变量 `CLAUDE_CODE_SESSION_ID`；自动在 `~/.claude/projects/*/<id>.jsonl` 找本地会话路径并写入
  - 写 `state.json.session_ids` + `sessions[]`（去重、更新 `updated`）
- `sdd.sh resume <spec_dir>` 新增输出 `SESSION:: <id> | role | <本地 jsonl 路径>`；若当前 `CLAUDE_CODE_SESSION_ID` 未登记 → 输出 `NEW_SESSION:: ... 跑 sdd session`
- `sdd.sh refs <spec_dir>`：统一列出 session / plan 引用清单 + 本地路径存在性（`OK` / `MISSING`）+ `session_index` / `plan_index`；写入的路径一律规范化为绝对路径
- `sdd.sh touch` 每次更新状态时自动登记当前 env session id
- `scaffold.sh new` 自动把当前 session 写入新 spec `state.json`

### 新会话 / 归档会话纪律
1. 新会话开始续接先跑：`bash ~/.claude/skills/specs-engine/scripts/sdd.sh session <spec_dir> --record memory/session-record-*.md`
2. 在 spec `00_README` 会话关联段 / `references/会话索引_*.md` 加一行（含本地 jsonl 路径）
3. 会话归档后 jsonl 保留在 `~/.claude/projects/*/*.jsonl`；按 spec 路径/日期前缀 grep 或脚本检出（如 `spec-sessions.py <spec_dir_name>`）

## 六、plan 关联（v2.2 嵌入 SDD 引擎）

> **plan 是 Claude Code harness 自带的 plan 模式产物**（本地文件 `~/.claude/plans/<slug>.md`），**SDD 是自研引擎**（基于 spec-kit + superpowers，融合 grill-me 澄清 / ponytail 极简）。两者是「**执行工作副本 ↔ 规格事实源**」关系：plan 记"打算怎么做"，spec 记"结论/AC/任务/验证"。**一个 spec 可挂多份 plan**（多个会话、多次 plan），故用数组。

### state.json 字段
```json
"plans": [
  {"path": "/Users/<u>/.claude/plans/<slug>.md", "session": "<claude session id>",
   "updated": "YYYY-MM-DD HH:MM", "registered_at": "YYYY-MM-DD HH:MM", "note": "..."}
],
"plan_index": "references/plan索引_<主题>.md"
```
- `updated` = plan 文件最后修改时间（文件 mtime，反映计划最近一次改动）；`registered_at` = 首次登记时间。
- plan 文件是本地工作副本；冲突时**以 spec 目录（00~05 / execution-log）为准**。

### 命令（sdd.sh）
- `sdd.sh plan <spec_dir> [--path plan.md] [--id SID] [--note "..."] [--index plan索引.md]`
  - 传 `--path` → 登记该 plan；可重复调用登记多份
  - 不传 `--path` → 按 `CLAUDE_CODE_SESSION_ID`（或 `--id`）在会话 jsonl 里 `grep -oE 'plans/[A-Za-z0-9_-]+\.md'` 反查该会话用过的所有 plan 并登记
- `sdd.sh touch` / `sdd.sh session` 自动登记当前会话的 plan（`grep` 毫秒级，不拖慢）
- `scaffold.sh new` 自动登记当前会话 plan
- `sdd.sh resume` 输出 `PLAN:: <path> | <updated>`；当前会话有未登记 plan → `NEW_PLAN:: <path>（未登记 → 跑: sdd plan <spec_dir>）`
- `sdd.sh refs <spec_dir>`：统一查看 plan 引用是否仍然存在（`OK` / `MISSING`）

### 纪律
1. 新 spec / 新会话在 plan 落盘后跑一次 `sdd.sh plan <spec_dir>`（或 `sdd.sh touch` 已自动带）。
2. 一个 spec 对应多份 plan 属正常（多会话 / 多轮 plan）；`plans[]` 全量保留，不覆盖。
3. 交接/续跑：`sdd.sh resume` 的 `PLAN::` 行给出 plan 路径，先读 plan 了解打算怎么做，再以 spec 的 AC/任务/execution-log 为准推进。
4. 存量 spec 补登记：对已登记 `sessions[]` 的 spec 跑 `sdd.sh plan <spec_dir> --id <sid>` 逐个 session 反查。
