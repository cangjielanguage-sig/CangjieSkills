# -*- coding: utf-8 -*-
"""cangjie-hmos-auto-case-eval 批处理驱动脚本（skill 的脚本化入口）。

定位：
  1. 没有 code-gen：被测实现就是 repo 现状，Step 0 只有 0_preflight/0_build/0_install_launch。
  2. 默认 stages = 0,A,B,C1,C2,D —— 评测报告是默认终点，不是可选项。

职责：
  init   校验输入 → 固定全部文件读写路径 → 生成 run_config.json + 目录骨架 + 步骤计划。
  status 查看 run_config.json 与各步骤完成状态。

之后 agent 读 run_config.json 逐步执行：每步完成写 logs/<step>.done，
并把该步读/写的文件追加到 logs/manifest.jsonl（文件级审计）。

用法：
  python run_pipeline.py init --spec <spec.md> --repo <App仓库根> --out-dir <输出根>/<app>_spec_eval \
      [--device <hdc目标>] [--bundle <bundleName>] [--ability EntryAbility] \
      [--base-commit <sha>] [--stages 0,A,B,C1,C2,D] [--require-approval] [--allow-c-drive]
  python run_pipeline.py status --out-dir <out-dir>
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

DONE_SUFFIX = ".done"


def sh(cmd, cwd=None):
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=30,
                           shell=(os.name == "nt"))
        return r.returncode, (r.stdout or "") + (r.stderr or "")
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


def read_bundle_from_repo(repo: Path):
    """从 AppScope/app.json5 读 bundleName；module.json5 读 ability 名。"""
    bundle = ability = None
    app_json5 = repo / "AppScope" / "app.json5"
    if app_json5.exists():
        m = re.search(r'["\']?bundleName["\']?\s*[:=]\s*["\']([^"\']+)',
                      app_json5.read_text(encoding="utf-8", errors="ignore"))
        bundle = m.group(1) if m else None
    for module in list(repo.glob("**/src/main/module.json5"))[:1]:
        src = module.read_text(encoding="utf-8", errors="ignore")
        m = (re.search(r'"name"\s*:\s*["\'](\w+Ability)["\']', src)
             or re.search(r"name\s*[:=]\s*['\"](\w+Ability)", src))
        ability = m.group(1) if m else None
    return bundle, ability


def device_online(device: str):
    hdc = os.environ.get("HDC_PATH") or "hdc"
    code, out = sh([hdc, "list", "targets"])
    return code == 0 and device in out


def build_plan(cfg: dict) -> list:
    """步骤计划：每步的 runner、输入、输出（全部显式路径）。

    注意：本流水线【没有】代码生成步骤——repo 现状即被测实现，
    与 spec 不符的部分在 Step B/D 登记为缺陷候选，而不是修代码。
    """
    o = Path(cfg["out_dir"])
    repo = Path(cfg["repo"])
    stages = cfg["stages"]
    feature = o / cfg["feature_md"]
    scan_dir = o / "scan"
    tests_pkg = o / cfg["tests_pkg_dir"]
    log = lambda n: str(o / "logs" / n)  # noqa: E731

    steps = [
        {
            "id": "0_preflight",
            "runner": "agent",
            "desc": "确认 repo 已含可构建实现，登记「已有产物」决策；设备决策按预检→预案；真机加签名材料预检（signingConfigs 三文件存在性，缺则提示一次性 IDE 自动签名）",
            "inputs": {"repo": str(repo), "device": cfg["device"]},
            "outputs": {"decision": log("0_preflight.done")},
            "gate": "manifest 登记设备决策与理由；无任何代码生成动作",
        },
        {
            "id": "0_build",
            "runner": "agent+shell",
            "desc": "ohpm install + hvigorw assembleHap（模拟器取 unsigned；真机取 signed）",
            "inputs": {"repo": str(repo)},
            "outputs": {"hap": "<repo>/**/build/default/outputs/default/*.hap（实际路径回填 manifest）",
                        "build_log": log("step0_build.log")},
            "gate": "HAP 落盘；预检：HAP 内 so 架构与设备 ABI 匹配",
        },
        {
            "id": "0_install_launch",
            "runner": "agent+shell",
            "desc": "hdc install -r + aa start + dumpLayout 验证真实渲染 + 入场探针",
            "inputs": {"hap": "step0_build 回填路径", "device": cfg["device"]},
            "outputs": {"launch_dump": log("step0_launch_dump.json")},
            "gate": "探针结论登记进 feature 文档观测基线",
        },
        {
            "id": "A_feature",
            "runner": "agent",
            "desc": "纯 spec → 原子 Scenario feature 文档（量词展开/名词实例化/不外推/组合链/visited 含起点）；自动化不可测条目标 MANUAL（横竖屏/折叠屏/定位/相机/主观动画等）并写明原因与建议人工步骤",
            "inputs": {"spec": cfg["spec"]},
            "outputs": {"feature_md": str(feature)},
            "gate": "auto-approve（--require-approval 时等待用户确认）；MANUAL 条目不为凑数强行自动化",
        },
        {
            "id": "B_scan",
            "runner": "agent+脚本",
            "desc": "逐 Scenario uitest dumpLayout 实扫实例化锚点 + EXTRA/缺陷候选登记；MANUAL 条目跳过实扫、标注「留人工」、不产生 EX 编号",
            "inputs": {"feature_md": str(feature), "device": cfg["device"]},
            "outputs": {"scan_dir": str(scan_dir),
                        "anchor_table": "追加进 feature_md 的实扫实例化区"},
            "gate": "每个非 MANUAL Scenario 有锚点结论（找到/未找到）；dump 存档齐全",
        },
        {
            "id": "C1_gen_tests",
            "runner": "agent",
            "desc": "生成自包含 unittest 包（labels/helpers/spec1_test），1 Scenario = 1 test method（MANUAL 除外）；13 项自检闸门",
            "inputs": {"feature_md": str(feature), "scan_dir": str(scan_dir)},
            "outputs": {"tests_pkg": str(tests_pkg),
                        "files": ["labels.py", "helpers.py", "spec1_test.py", "__init__.py"],
                        "gate_script": log("c1_selfcheck.py")},
            "gate": "全部非 MANUAL Scenario 均有用例；spec 条目全映射（method+MANUAL 清单）；断言消息带实测值 repr；13/13 闸门通过（含第 13 项定位器离线预演：method 定位字面量须在 scan/*.json + launch dump 并集中命中，动态定位器白名单豁免须注明证据来源）",
        },
        {
            "id": "C2_run",
            "runner": "agent+shell",
            "desc": "python -m unittest spec1_test -v 真机回归全量执行 + 失败定性（用例bug 修断言重跑 / app缺陷 进报告）；用例 ≥20 条或预估 >20 分钟时双模拟器分片并行（helpers 经 HDC_TARGET 选设备，分片间不共享持久化状态）",
            "inputs": {"tests_pkg": str(tests_pkg), "device": cfg["device"]},
            "outputs": {"run_log": log("run_full.log"),
                        "failure_triage": log("failure_triage.md")},
            "gate": "每条失败有定性结论；rerun 硬规则：修复后仅单跑受影响用例（unittest 指定 method），禁止整轮全量重跑，最终统计=各轮合并且报告登记各轮耗时",
        },
        {
            "id": "D_report",
            "runner": "agent",
            "desc": "评测报告 eval_report.md（复制 report_template.md 填【】占位符；用例总表/通过率/耗时汇总/失败用例分析/人工测试清单/执行环境/结论建议）",
            "inputs": {"run_log": log("run_full.log"), "feature_md": str(feature),
                       "done_markers": "logs/*.done（含各步 elapsed，用于耗时汇总）"},
            "outputs": {"report": str(o / "eval_report.md"),
                        "report_html": str(o / "eval_report.html")},
            "gate": "报告含全部必需小节；用例总表必须列出全部用例（spec 场景 + EXTRA 都计入通过率）；结果列只写 通过/失败/MANUAL（不得用 expectedFailure/skip 改变统计口径）；含'失败用例分析'小节（每条失败：预期行为/实际行为/证据/原因判定，须详细）；md 完成后运行 scripts/gen_html_report.py --out-dir <out_dir> 生成 eval_report.html；生成失败时 D 保持 pending，修复 md 后重跑，不得降级为警告或登记后跳过",
        },
    ]
    allow = set(stages)
    step_stage = {"0_preflight": "0", "0_build": "0", "0_install_launch": "0",
                  "A_feature": "A", "B_scan": "B", "C1_gen_tests": "C1",
                  "C2_run": "C2", "D_report": "D"}
    if allow and set(step_stage.values()) - allow != set(step_stage.values()):
        steps = [s for s in steps
                 if step_stage[s["id"]] in allow
                 or (step_stage[s["id"]] == "0" and "0" in allow)]
    return steps


def cmd_init(args):
    spec = Path(args.spec).resolve()
    repo = Path(args.repo).resolve()
    out_dir = Path(args.out_dir).resolve()
    errors = []
    if not spec.is_file():
        errors.append(f"spec 不存在: {spec}")
    if not (repo / ".git").exists():
        errors.append(f"repo 不是 git 仓库: {repo}")
    drive = out_dir.drive.upper()
    if drive.startswith("C:") and not args.allow_c_drive:
        errors.append(f"out-dir 在 C 盘（默认拒绝写 C）：{out_dir}；确认的话加 --allow-c-drive")
    if errors:
        print("[init] 输入校验失败：")
        for e in errors:
            print("  -", e)
        return 2

    if args.base_commit:
        code, out = sh(["git", "checkout", "-B", args.base_branch, args.base_commit], cwd=str(repo))
        if code != 0:
            print(f"[init] base_commit 固定失败：{out.strip()[:300]}")
            return 2

    bundle, ability = args.bundle, args.ability
    if not bundle:
        bundle, ability = read_bundle_from_repo(repo)
    if not bundle:
        print("[init] 未能从 AppScope/app.json5 解析 bundleName，请用 --bundle 显式指定")
        return 2

    app = repo.name
    device = args.device
    if not device:
        # 缺省自动探测：取第一台在线设备（真机优先于模拟器端口号段）
        hdc = os.environ.get("HDC_PATH") or "hdc"
        code, out = sh([hdc, "list", "targets"])
        if code == 0:
            targets = [t.strip() for t in out.splitlines() if t.strip() and t.strip() != "[Empty]"]
            device = targets[0] if targets else None
    online = bool(device) and device_online(device)
    (out_dir / "logs").mkdir(parents=True, exist_ok=True)
    (out_dir / "scan").mkdir(exist_ok=True)
    tests_pkg_dir = f"hypium_{app.lower()}_spec_eval/py_tests"
    (out_dir / tests_pkg_dir).mkdir(parents=True, exist_ok=True)

    cfg = {
        "schema": "cangjie-hmos-auto-case-eval/run_config@1",
        "created_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "app": app,
        "spec": str(spec),
        "repo": str(repo),
        "base_commit": args.base_commit,
        "base_branch": args.base_branch,
        "bundle": bundle,
        "ability": ability or "EntryAbility",
        "device": device,
        "device_online_at_init": online,
        "require_approval": args.require_approval,
        "stages": [s.strip().upper() for s in args.stages.split(",") if s.strip()],
        "out_dir": str(out_dir),
        "feature_md": f"{app}_spec_features.md",
        "tests_pkg_dir": tests_pkg_dir,
        "report": str(out_dir / "eval_report.md"),
        "manifest": str(out_dir / "logs" / "manifest.jsonl"),
        "no_code_gen": True,
    }
    cfg["steps"] = build_plan(cfg)
    (out_dir / "run_config.json").write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    (out_dir / "logs" / "manifest.jsonl").write_text("", encoding="utf-8")

    print(f"[init] OK  app={app}  bundle={bundle}  device={device}({'在线' if online else '离线，设备步骤前需上线'})")
    print(f"[init] no_code_gen=True（repo 现状即被测实现）  stages={cfg['stages']}")
    print(f"[init] run_config -> {out_dir / 'run_config.json'}")
    for s in cfg["steps"]:
        ins = "; ".join(f"{k}={v}" for k, v in s["inputs"].items() if isinstance(v, str))
        outs = "; ".join(f"{k}={v}" for k, v in s["outputs"].items() if isinstance(v, str))
        print(f"  [{s['id']}] {s['runner']}\n      in : {ins}\n      out: {outs}")
    return 0


def cmd_status(args):
    cfg_path = Path(args.out_dir).resolve() / "run_config.json"
    if not cfg_path.is_file():
        print(f"[status] 未找到 {cfg_path}，先运行 init")
        return 2
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    logs = Path(cfg["out_dir"]) / "logs"
    print(f"run: {cfg['app']}  stages={cfg['stages']}  no_code_gen={cfg.get('no_code_gen')}")
    for s in cfg["steps"]:
        marker = logs / (s["id"] + DONE_SUFFIX)
        state = "DONE" if marker.is_file() else "pending"
        extra = ""
        if marker.is_file():
            try:
                extra = " | " + marker.read_text(encoding="utf-8")[:80]
            except Exception:  # noqa: BLE001
                pass
        print(f"  {state:7s} {s['id']:20s} {s['desc'][:46]}{extra}")
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_init = sub.add_parser("init", help="校验输入并生成 run_config.json + 目录骨架")
    p_init.add_argument("--spec", required=True, help="spec 文件路径（期望唯一来源）")
    p_init.add_argument("--repo", required=True, help="被测 app 的 git 仓库根（现状即被测实现）")
    p_init.add_argument("--out-dir", required=True, help="本次运行的输出根目录（所有产物固定在此之下）")
    p_init.add_argument("--device", default=os.environ.get("TARGET_DEVICE"), help="hdc 目标（缺省自动探测在线设备）")
    p_init.add_argument("--bundle", default=None, help="bundleName（缺省从 AppScope/app.json5 解析）")
    p_init.add_argument("--ability", default=None, help="ability 名（缺省从 module.json5 解析）")
    p_init.add_argument("--base-commit", default=None, help="固定 repo 到该 commit（创建并检出基准分支）")
    p_init.add_argument("--base-branch", default="spec-eval-base", help="固定 HEAD 用的基准分支名")
    p_init.add_argument("--stages", default="0,A,B,C1,C2,D",
                        help="执行到哪些阶段，默认 0,A,B,C1,C2,D（评测报告为默认终点）")
    p_init.add_argument("--require-approval", action="store_true", help="Step A 保留人工确认闸（默认自动过闸）")
    p_init.add_argument("--allow-c-drive", action="store_true", help="允许 out-dir 在 C 盘（默认拒绝）")
    p_init.set_defaults(fn=cmd_init)

    p_st = sub.add_parser("status", help="查看各步骤完成状态")
    p_st.add_argument("--out-dir", required=True)
    p_st.set_defaults(fn=cmd_status)

    args = ap.parse_args()
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
