# CHANGELOG — xingtu-sdd

## 2026-11-23

- **specs-engine 门禁新增 V-7 `_prompt` 必录**（`scripts/validator-check.sh`）：`_prompt/` 目录存在但除 README.md 外无文件时 —— 新建 spec（目录名日期戳 ≥ 20261123）报 ERROR，存量 spec 报 WARN 不追溯。动机：`--with-artifacts` 只建空壳，原始提示从未录入也不报错，产出可重做、输入不可复现。
- **模板语义修正**（`templates/00_README.md`）：`_prompt/` 行由「【按需】…不需要则删本行」改为「【必录·原始提示】…目录建了就必录，只有 README = 未完成」。

## 2026-11-02

- 本轮合入 XGT-GOV-001 仓库级 agent guidance（PR #2），完成 specs-engine 回写证据三目录特性包（三方一致 + 文档刷新 v2.1）。

doubao
