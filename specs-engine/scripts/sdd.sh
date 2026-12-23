#!/bin/bash
# ============================================================================
# sdd — Spec 驱动开发 v2 命令（断代续传 / worktree 并行 / Dashboard / 知识回流）
# 纯 bash + python3(mac/linux 自带)，无第三方依赖。
#
#   sdd status   <spec_dir>              机器可读状态总览
#   sdd resume   <spec_dir>              三行断点续传（上次到哪/挂什么/下一步）
#   sdd touch    <spec_dir> [--stage X] [--status X] [--tail "..."] [--decision D1=yes] [--hyp H1=confirmed]
#                                        更新 state.json（执行 agent 的写原语；自动登记当前 CLAUDE_CODE_SESSION_ID）
#   sdd session  <spec_dir> [--id ID] [--path jsonl] [--record memory文件] [--role main|related] [--note "..."] [--index 会话索引.md]
#                                        把当前会话登记进 state.json session_ids / sessions[]（含本地 jsonl 路径）
#   sdd plan     <spec_dir> [--path plan.md] [--id SID] [--note "..."] [--index plan索引.md]
#                                        把 Claude Code plan 文件登记进 state.json plans[]（path/session/updated/registered_at）
#                                        不传 --path 时，从当前会话 jsonl 自动找该会话用过的 plan（可多个）
#   sdd refs     <spec_dir>              查看 session / plan 引用清单 + 本地路径存在性（OK/MISSING）
#   sdd start    <phase> [--worktree]    开一个并行 phase（worktree 隔离）
#   sdd merge    <worktree_name>         合并并行 phase 回主线
#   sdd dashboard <specs_parent>          跨 spec 聚合看板
#   sdd recall   <关键词>                检索 case-studies 复用
#   sdd archive  <spec_dir> <file> [--version Vx] [--reason "..."]
#                                        归档一版：移入 _archive/ + README 加行 + execution-log 记账
# ============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
TPL="$HERE/templates"
CASES="$HERE/../case-studies"

# ---------- python3 JSON helpers ----------
py() { python3 - "$@" <<'PYEOF'
import sys, json, os
cmd = sys.argv[1]
p = sys.argv[2]
def load():
    if not os.path.exists(p): return {}
    try: return json.load(open(p, encoding="utf-8"))
    except: return {}
def save(d): json.dump(d, open(p,"w",encoding="utf-8"), ensure_ascii=False, indent=2)
import glob, os as _os, subprocess as _sp
from datetime import datetime as _dt
def _now(): return _dt.now().strftime("%Y-%m-%d %H:%M")
def _find_session_path(sid):
    if not sid: return ""
    g = glob.glob(_os.path.expanduser("~/.claude/projects/*/" + sid + ".jsonl"))
    return g[0] if g else ""
def _find_plans_for_session(sid):
    """Claude Code plan 文件落在 ~/.claude/plans/<slug>.md；从会话 jsonl 里反查该会话用过的 plan（可多个）"""
    if not sid: return []
    jp = _find_session_path(sid)
    if not jp or not _os.path.exists(jp): return []
    try:
        out = _sp.run(["grep", "-oE", r"plans/[A-Za-z0-9_-]+\.md", jp], capture_output=True, text=True).stdout
    except Exception:
        return []
    seen = []
    for line in out.splitlines():
        p = _os.path.expanduser("~/.claude/plans/" + _os.path.basename(line.strip()))
        if _os.path.exists(p) and p not in seen: seen.append(p)
    return seen
def _plan_time(path):
    try: return _dt.fromtimestamp(_os.path.getmtime(path)).strftime("%Y-%m-%d %H:%M")
    except Exception: return ""
def _register_plan(d, path, sid="", note="", index=""):
    if not path: return False
    path = _os.path.abspath(_os.path.expanduser(path))
    if not _os.path.exists(path) and not path.endswith(".md"):
        cand = _os.path.expanduser("~/.claude/plans/" + _os.path.basename(path) + ".md")
        if _os.path.exists(cand): path = cand
    plans = d.setdefault("plans", [])
    hit = next((x for x in plans if x.get("path") == path), None)
    if hit is None:
        hit = {"path": path}
        plans.append(hit)
    if sid: hit["session"] = sid
    if note: hit["note"] = note
    hit["updated"] = _plan_time(path) or hit.get("updated") or _now()
    hit.setdefault("registered_at", _now())
    if index: d["plan_index"] = index
    d["updated"] = _now()
    return True
def _register_session_plans(d, sid, note=""):
    n = 0
    for p in _find_plans_for_session(sid):
        if _register_plan(d, p, sid, note): n += 1
    return n
def _register_session(d, sid, path="", record="", role="main", note="", index=""):
    if not sid: return False
    if not path: path = _find_session_path(sid)
    elif path: path = _os.path.abspath(_os.path.expanduser(path))
    ids = d.setdefault("session_ids", [])
    if sid not in ids: ids.append(sid)
    sessions = d.setdefault("sessions", [])
    hit = next((x for x in sessions if x.get("id") == sid), None)
    if hit is None:
        hit = {"id": sid, "role": role, "note": note}
        sessions.append(hit)
    if not hit.get("role"): hit["role"] = role
    hit["path"] = path or hit.get("path", "")
    if path:
        parts = path.replace("\\","/").split("/")
        hit["project"] = parts[-2] if len(parts) >= 2 else hit.get("project", "")
    if record: hit["record"] = record
    if note: hit["note"] = note
    hit["updated"] = _now()
    if index: d["session_index"] = index
    d["updated"] = _now()
    return True

if cmd == "get":
    d = load(); print(json.dumps(d, ensure_ascii=False))
elif cmd == "touch":
    # args: touch <path> --stage X --status X --tail "..." --set-stage X done --decision K=V --hyp K=V
    d = load()
    _cur = _os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    _register_session(d, _cur)
    _register_session_plans(d, _cur)
    i = 3
    while i < len(sys.argv):
        a = sys.argv[i]
        if a == "--stage" or a == "--status":
            d[a[2:]] = sys.argv[i+1]; i += 2
        elif a == "--tail":
            d["tail"] = sys.argv[i+1]; i += 2
        elif a == "--set-stage":
            stage, val = sys.argv[i+1].split("=",1)
            d.setdefault("stages",{}).setdefault(stage,{})["done"] = (val=="done")
            d["stages"][stage]["updated"] = sys.argv[i+2] if i+2 < len(sys.argv) and sys.argv[i+2][0]!="-" else d["stages"][stage].get("updated")
            i += 3 if i+2 < len(sys.argv) and sys.argv[i+2][0]!="-" else 2
        elif a == "--decision":
            k,v = sys.argv[i+1].split("=",1)
            for dec in d.get("open_decisions",[]):
                if dec["id"]==k: dec["decided"]=True; dec["value"]=v
            i += 2
        elif a == "--hyp":
            k,v = sys.argv[i+1].split("=",1)
            for h in d.get("hypotheses",[]):
                if h["id"]==k: h["status"]=v
            i += 2
        else:
            i += 1
    from datetime import datetime
    d["updated"] = datetime.now().strftime("%Y-%m-%d %H:%M")
    save(d)
    print("ok")
elif cmd == "resume":
    d = load()
    if not d:
        print("NO_STATE"); sys.exit(2)
    # 找第一个未 done 的 stage
    order = ["analysis","requirements","design","tasks","validating","executing"]
    nxt = next((s for s in order if not d.get("stages",{}).get(s,{}).get("done",False)), "done")
    pending_dec = [x for x in d.get("open_decisions",[]) if not x.get("decided")]
    open_hyp   = [x for x in d.get("hypotheses",[]) if x.get("status")=="open"]
    print("WHERE::" + (d.get("tail") or "(无断点记录)"))
    print("PENDING_DEC::" + ("; ".join(f"{x['id']} {x['question']}(默认:{x.get('default','')})" for x in pending_dec) or "无"))
    print("NEXT::" + (f"下一阶段={nxt}" if nxt!="done" else "全部阶段完成，走置✅门禁"))
    if open_hyp:
        print("OPEN_HYP::" + "; ".join(f"{x['id']} {x['claim']}" for x in open_hyp))
    sess = d.get("sessions") or []
    if sess:
        print("SESSION::" + "; ".join(f"{x.get('id','')} | {x.get('role','main')} | {x.get('path','(无本地路径)')}" for x in sess[:4]))
        cur = _os.environ.get("CLAUDE_CODE_SESSION_ID", "")
        if cur and cur not in [x.get("id") for x in sess]:
            print("NEW_SESSION::" + cur + " （未登记 → 跑: sdd session <spec_dir>）")
    plans = d.get("plans") or []
    if plans:
        print("PLAN::" + "; ".join(f"{x.get('path','')} | {x.get('updated','')}" for x in plans[:4]))
    cur = _os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if cur:
        known = {x.get("path") for x in plans}
        for _p in _find_plans_for_session(cur):
            if _p not in known:
                print("NEW_PLAN::" + _p + " （未登记 → 跑: sdd plan <spec_dir>）")
elif cmd == "session":
    # session <state.json> <sid> <path> <record> <role> <note> <index>
    d = load()
    sid, path, record, role, note, index = (sys.argv[3:] + [""]*6)[:6]
    ok = _register_session(d, sid, path, record, role or "main", note, index)
    if not ok: print("NO_SESSION_ID（未传 --id 且无 CLAUDE_CODE_SESSION_ID）"); sys.exit(3)
    _register_session_plans(d, sid)
    save(d)
    print("SESSION_REGISTERED::" + sid + " :: " + (path or _find_session_path(sid) or "(未找到本地 jsonl)"))
elif cmd == "plan":
    # plan <state.json> <sid> <path> <note> <index>
    d = load()
    sid, path, note, index = (sys.argv[3:] + [""]*4)[:4]
    if path:
        ok = _register_plan(d, path, sid, note, index)
        if not ok: print("NO_PLAN"); sys.exit(3)
        save(d)
        print("PLAN_REGISTERED::" + _os.path.abspath(_os.path.expanduser(path)) + " | session=" + (sid or "-") + " | updated=" + (_plan_time(_os.path.expanduser(path)) or _now()))
    else:
        found = _find_plans_for_session(sid)
        if not found: print("NO_PLAN（当前会话未见 plan 文件；可加 --path 显式指定）"); sys.exit(3)
        for _pp in found: _register_plan(d, _pp, sid, note, index)
        save(d)
        for _pp in found:
            print("PLAN_REGISTERED::" + _pp + " | session=" + (sid or "-") + " | updated=" + (_plan_time(_pp) or _now()))
elif cmd == "refs":
    d = load()
    si = d.get("session_index") or ""
    pi = d.get("plan_index") or ""
    print("SESSION_INDEX::" + (si or "-"))
    for x in (d.get("sessions") or []):
        p = x.get("path","")
        ok = "OK" if (p and _os.path.exists(_os.path.expanduser(p))) else "MISSING"
        print("SESSION::" + " | ".join([ok, x.get("id",""), x.get("role","main"), p or "(无本地路径)", ("record=" + x.get("record","")) if x.get("record") else "", ("note=" + x.get("note","")) if x.get("note") else ""]))
    print("PLAN_INDEX::" + (pi or "-"))
    for x in (d.get("plans") or []):
        p = x.get("path","")
        ok = "OK" if (p and _os.path.exists(_os.path.expanduser(p))) else "MISSING"
        print("PLAN::" + " | ".join([ok, p or "(空)", "session=" + (x.get("session","") or "-"), "updated=" + (x.get("updated","") or "-"), ("note=" + x.get("note","")) if x.get("note") else ""]))
elif cmd == "dash":
    # dashboard: scan parent dir
    parent = sys.argv[2]
    rows=[]
    for name in sorted(os.listdir(parent)):
        sp = os.path.join(parent,name)
        sj = os.path.join(sp,"state.json")
        if os.path.isdir(sp) and os.path.exists(sj):
            d=load()
            order=["analysis","requirements","design","tasks","validating","executing"]
            done=sum(1 for s in order if d.get("stages",{}).get(s,{}).get("done"))
            rows.append((name, d.get("depth","?"), d.get("task_type","?"), d.get("status","?"), f"{done}/6", d.get("updated","?"), (d.get("tail") or "")[:40]))
    # markdown table
    print("| Spec | 档位 | 类型 | 状态 | 阶段 | 更新 | 断点 |")
    print("|---|---|---|---|---|---|---|")
    for r in rows: print("| " + " | ".join(r) + " |")
PYEOF
}

usage() {
  sed -n '2,24p' "$0"; exit 1
}

cmd="${1:-}"; [ $# -ge 1 ] || usage
shift

case "$cmd" in
  status)
    dir="${1:-.}"; [ -f "$dir/state.json" ] || { echo "❌ $dir/state.json 不存在（老 spec 先跑 sdd touch 初始化）"; exit 1; }
    py get "$dir/state.json" | python3 -m json.tool
    ;;
  resume)
    dir="${1:-.}"
    if [ ! -f "$dir/state.json" ]; then
      echo "⚠️  无 state.json，降级读 execution-log 尾部："
      [ -f "$dir/execution-log.md" ] && tail -15 "$dir/execution-log.md" || echo "(也无 execution-log.md)"
      exit 0
    fi
    py resume "$dir/state.json"
    echo "--- execution-log 尾部（交叉核对）---"
    [ -f "$dir/execution-log.md" ] && tail -8 "$dir/execution-log.md" || echo "(无)"
    ;;
  touch)
    dir="${1:-.}"; shift
    [ -f "$dir/state.json" ] || cp "$TPL/state.json" "$dir/state.json"
    py touch "$dir/state.json" touch "$dir/state.json" "$@"
    ;;
  session)
    dir="${1:-.}"; shift
    [ -f "$dir/state.json" ] || cp "$TPL/state.json" "$dir/state.json"
    sid="${CLAUDE_CODE_SESSION_ID:-}"; path=""; record=""; role="main"; note=""; index=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --id) sid="${2:-}"; shift 2 ;;
        --path) path="${2:-}"; shift 2 ;;
        --record) record="${2:-}"; shift 2 ;;
        --role) role="${2:-}"; shift 2 ;;
        --note) note="${2:-}"; shift 2 ;;
        --index) index="${2:-}"; shift 2 ;;
        *) echo "❌ 未知参数: $1" >&2; exit 1 ;;
      esac
    done
    py session "$dir/state.json" "$sid" "$path" "$record" "$role" "$note" "$index"
    ;;
  plan)
    dir="${1:-.}"; shift
    [ -f "$dir/state.json" ] || cp "$TPL/state.json" "$dir/state.json"
    sid="${CLAUDE_CODE_SESSION_ID:-}"; path=""; note=""; index=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --path) path="${2:-}"; shift 2 ;;
        --id) sid="${2:-}"; shift 2 ;;
        --note) note="${2:-}"; shift 2 ;;
        --index) index="${2:-}"; shift 2 ;;
        *) echo "❌ 未知参数: $1" >&2; exit 1 ;;
      esac
    done
    py plan "$dir/state.json" "$sid" "$path" "$note" "$index"
    ;;
  refs)
    dir="${1:-.}"
    [ -f "$dir/state.json" ] || { echo "❌ $dir/state.json 不存在"; exit 1; }
    py refs "$dir/state.json"
    ;;
  start)
    phase="${1:?用法: sdd start <phase> [--worktree]}"; shift
    wt=0; [ "${1:-}" = "--worktree" ] && wt=1
    cur=$(basename "$(pwd)")
    if [ "$wt" = "1" ]; then
      branch="sdd/${cur}/${phase}"
      wt_dir="../.worktrees/${cur}-${phase}"
      git rev-parse --git-dir >/dev/null 2>&1 || { echo "❌ worktree 需在 git 仓内"; exit 1; }
      git worktree add "$wt_dir" -b "$branch" 2>&1
      echo "✅ 已建 worktree: $wt_dir (分支 $branch)"
      echo "   → 子 agent 在 $wt_dir 内跑，完成后: sdd merge ${cur}-${phase}"
    else
      echo "ℹ️  非 worktree 模式：直接在主线推进 $phase"
    fi
    echo "   开工首条必记：execution-log 追加澄清状态；sdd touch . --stage executing --tail \"开始 $phase\""
    ;;
  merge)
    name="${1:?用法: sdd merge <worktree_name>}"
    wt_dir="../.worktrees/$name"
    [ -d "$wt_dir" ] || { echo "❌ 无此 worktree: $wt_dir"; exit 1; }
    branch=$(cd "$wt_dir" && git branch --show-current)
    echo "→ 合并 $branch 回当前分支前，请人工核对："
    echo "   1) git -C $wt_dir status    有无未提交"
    echo "   2) 有无共改文件冲突（契约目录是否先行）"
    echo "   3) 验收认磁盘产物（实跑/grep），不轻信子 agent 自述"
    read -rp "核对无误？输入 y 合并: " ok
    if [ "$ok" = "y" ]; then
      git merge --no-ff "$branch" -m "sdd merge: $phase" 2>/dev/null || echo "⚠️ 有冲突，人工解后再 git worktree remove $wt_dir"
      echo "✅ 已合并。清理: git worktree remove $wt_dir"
    fi
    ;;
  dashboard)
    parent="${1:-.}"
    echo "# SDD Dashboard: $parent"
    py dash "$parent"
    echo ""
    echo "## 任务类型分布"
    for d in "$parent"/*/; do
      [ -f "$d/state.json" ] || continue
      python3 -c "import json,sys; d=json.load(open('$d/state.json')); print(d.get('task_type','?'),d.get('depth','?'))"
    done | sort | uniq -c | sort -rn
    ;;
  recall)
    kw="${*:?用法: sdd recall <关键词>}"
    echo "🔍 在 case-studies 检索: $kw"
    grep -ril "$kw" "$CASES" 2>/dev/null || echo "(无命中)"
    echo "---"
    grep -rh "$kw" "$CASES" 2>/dev/null | head -10 || true
    ;;
  archive)
    dir="${1:?用法: sdd archive <spec_dir> <file> [--version Vx] [--reason \"...\"]}"; shift
    file="${1:?缺少要归档的文件路径}"; shift
    ver=""; reason="未注明"
    while [ $# -gt 0 ]; do
      case "$1" in
        --version) ver="${2:-}"; shift 2 ;;
        --reason)  reason="${2:-}"; shift 2 ;;
        *) echo "❌ 未知参数: $1" >&2; exit 1 ;;
      esac
    done
    ar="$dir/_archive"; arreadme="$ar/README.md"
    if [ ! -f "$arreadme" ]; then
      echo "❌ $arreadme 不存在 —— 先建 _archive/ 与 README（scaffold.sh new … --with-artifacts）" >&2; exit 1
    fi
    if [ ! -f "$file" ]; then
      echo "❌ 文件不存在: $file" >&2; exit 1
    fi
    # 幂等：已在 _archive 内 → 跳过
    if [ "$(cd "$(dirname "$file")" && pwd)" = "$(cd "$ar" && pwd)" ]; then
      echo "ℹ️  已归档，跳过: $(basename "$file")"; exit 0
    fi
    base="$(basename "$file")"; dst="$ar/$base"
    if [ -e "$dst" ]; then
      echo "❌ 目标已存在，中止（不覆盖）: $dst" >&2; exit 1
    fi
    if [ -z "$ver" ]; then
      ver=$(printf '%s' "$base" | grep -oE '[Vv][0-9]+' | head -1 | tr 'v' 'V' || true)
    fi
    if [ -z "$ver" ]; then
      echo "❌ 无法从文件名推断版本，请用 --version 指定" >&2; exit 1
    fi
    stamp=$(date '+%Y-%m-%d')
    mv "$file" "$dst"
    # 索引表追加一行（插到表格最后一行之后，不追加到文件尾）
    row="| $ver | \`$base\` | — | $reason | $stamp |"
    if awk -v row="$row" '
        /^\|/ { last=NR }
        { buf[NR]=$0 }
        END {
          if (!last) { print "❌ 未找到索引表，请手工补行" > "/dev/stderr"; exit 1 }
          for (i=1; i<=NR; i++) { print buf[i]; if (i==last) print row }
        }' "$arreadme" > "${arreadme}.tmp"; then
      mv "${arreadme}.tmp" "$arreadme"
    else
      rm -f "${arreadme}.tmp"
      echo "⚠️  文件已移入 _archive，但索引行未写入 —— 请手工补：$row" >&2
    fi
    # 记账
    log="$dir/execution-log.md"
    if [ -f "$log" ]; then
      printf '\n### %s · 归档 %s\n\n- 动作：`sdd archive` 移入 `_archive/` 并登记\n- 产物：`_archive/%s`（%s）\n- 关键：作废原因「%s」\n- 验证方式：`validator-check.sh` V-6 归档对账\n- 状态：✅\n' \
        "$(date '+%Y-%m-%d %H:%M')" "$ver" "$base" "$ver" "$reason" >> "$log"
    else
      echo "⚠️  无 execution-log.md，跳过记账" >&2
    fi
    echo "✅ 已归档 ${base}（${ver}）"
    echo "   ① _archive/$base"
    echo "   ② _archive/README.md 已加行 — 作废原因：$reason"
    echo "   ③ execution-log.md 已记账"
    ;;
  *) usage ;;
esac
