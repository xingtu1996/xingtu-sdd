# CHANGELOG — xingtu-sdd

## 2026-12-23

- **参考 OpenSpec 补五件（v2.4）**：① `templates/02_requirements.md` 新增 **§6.5 校验规则表**（`ruleNum / rule / ruleType(UI·前端·后端) / needBackendCover / reference`）+ **§6.6 改动性质**（ADDED / MODIFIED / REMOVED / RENAMED；MODIFIED 须贴完整原块）② `references/core.md` §二 加「直接修（不建 spec）：拼写/格式/注释/恢复既有行为的单行修复」+ 拿不准就走 spec；§五 step0 改「先查后建」（查既有 spec / 待处理变更冲突 / 问补充文档）；§六 02_requirements 规范同步；新增 **§十二 能力级「当前真相」页** ③ 新增 `references/capability-spec.md`（capability spec vs 过程 spec、最小结构、回写规则、防腐）④ `SKILL.md` 路由表 + 读取导航补 capability-spec ⑤ `README.md` 目录树同步。动机：对照 OpenSpec 实践（四阶段 + 校验规则表 + 增量语法 + 能力规范页）补齐缺口。
- **session/plan 引用管理完善（v2.3）**：新增 `sdd.sh refs <spec_dir>` 统一查看 session/plan 引用清单 + 本地绝对路径存在性（`OK` / `MISSING`）+ index；`sdd session --path` 传入路径时自动规范化为绝对路径；usage 同步。补齐 session（v2.1）+ plan（v2.2）之后的「看一眼引用准不准」入口。
- **plan 关联嵌入引擎（v2.2）**：Claude Code harness 的 plan 文件（`~/.claude/plans/<slug>.md`）与 SDD spec 建立双向关联，**支持一个 spec 多份 plan**。`state.json` 模板新增 `plans[]`（`path / session / updated / registered_at / note`，`updated` 取 plan 文件 mtime）+ `plan_index`；`sdd.sh` 新增 `plan <spec_dir> [--path plan.md] [--id SID] [--note] [--index]`（缺省用 `grep -oE` 从当前会话 jsonl 反查该会话用过的 plan，可多个）；`touch` / `session` 自动登记当前会话 plan；`resume` 输出 `PLAN::` 与 `NEW_PLAN::`；`scaffold.sh new` 自动登记；`references/continuity.md` 新增 §六、`core.md` §七-B 第 7 条、`templates/00_README.md` Plan 关联行、`SKILL.md` 路由表与命令表同步。
- 动机：plan 是 harness 自带的本地工作副本，spec 是事实源——plan 多份（多会话/多轮）需全量留痕 + 带时间；`sdd resume` 接手时能直接看到 plan 路径。约定：冲突以 spec 为准。

## 2026-12-21

- **session 关联嵌入引擎**：`state.json` 模板新增 `session_ids / sessions[] / session_index`；`sdd.sh` 新增 `session <spec_dir>` 命令（读 `CLAUDE_CODE_SESSION_ID`，自动找本地 `~/.claude/projects/*/<id>.jsonl` 路径并写入；去重）；`sdd.sh touch` 自动登记当前 session；`sdd.sh resume` 输出 `SESSION:: <id> | role | <本地 jsonl 路径>` 与 `NEW_SESSION::` 提示；`scaffold.sh new` 自动登记当前 session；`references/continuity.md` 新增 §五、`core.md` §七-B 第 6 条、`templates/00_README.md` 会话关联行、`SKILL.md` 命令表同步。
- 动机：spec ↔ session 可溯源、归档后可按 spec 路径快速检出；与 `spec-sessions.py` 配套。

## 2026-11-23

- **specs-engine 门禁新增 V-7 `_prompt` 必录**（`scripts/validator-check.sh`）：`_prompt/` 目录存在但除 README.md 外无文件时 —— 新建 spec（目录名日期戳 ≥ 20261123）报 ERROR，存量 spec 报 WARN 不追溯。动机：`--with-artifacts` 只建空壳，原始提示从未录入也不报错，产出可重做、输入不可复现。
- **模板语义修正**（`templates/00_README.md`）：`_prompt/` 行由「【按需】…不需要则删本行」改为「【必录·原始提示】…目录建了就必录，只有 README = 未完成」。

## 2026-11-02

- 本轮合入 XGT-GOV-001 仓库级 agent guidance（PR #2），完成 specs-engine 回写证据三目录特性包（三方一致 + 文档刷新 v2.1）。

doubao
