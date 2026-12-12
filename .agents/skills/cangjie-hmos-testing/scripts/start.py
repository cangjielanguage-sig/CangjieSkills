# -*- coding: utf-8 -*-
"""cangjie-hmos-auto-case-eval 一键快速启动：环境自检 → init → 打印 agent 启动指令。

合并 check_env.py 与 run_pipeline.py init/status：
  python start.py --spec <spec.md> --repo <App仓库根> --out-dir <输出根> \
      [--device <hdc目标>] [其余 init 参数透传]

流程：
  1. 环境自检（check_env.py；任一 FAIL 即中止，WARN 不拦；--skip-env-check 可跳过）
  2. run_pipeline.py init（建 run_config.json + 目录 + 步骤计划）
  3. 打印给 agent 的启动指令模板与 status 命令——把模板原样发给编码 agent
     （Trae 等），agent 读 SKILL.md 按 run_config.json 执行 0→A→B→C1→C2→D。

init 的全部参数原样透传；本脚本额外接受 --deveco / --skip-env-check。
纯编排，不含业务逻辑。注意：本流水线没有代码生成步骤，
不需要任何 code-model 参数。
"""
import argparse
import subprocess
import sys
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent

# init 支持的全部参数（透传用）
INIT_ARGS = [
    "spec", "repo", "out-dir", "device",
    "bundle", "ability", "base-commit", "base-branch", "stages",
]
INIT_FLAGS = ["require-approval", "allow-c-drive"]


def sh(cmd):
    return subprocess.run([sys.executable, *map(str, cmd)]).returncode


def main():
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in INIT_ARGS:
        ap.add_argument(f"--{name}", default=None)
    for name in INIT_FLAGS:
        ap.add_argument(f"--{name}", action="store_true")
    ap.add_argument("--deveco", default=None,
                    help="DevEco 安装根目录（传给 check_env；缺省读 HARMONYOS_COMMANDLINE_HOME）")
    ap.add_argument("--skip-env-check", action="store_true",
                    help="跳过环境自检（不推荐，仅重复重跑时用）")
    args = ap.parse_args()

    # 1) 环境自检
    if not args.skip_env_check:
        print("== [1/3] 环境自检 (check_env.py) ==", flush=True)
        cmd = ["--deveco", args.deveco] if args.deveco else []
        if args.repo:
            cmd += ["--repo", args.repo]
        rc = sh([SCRIPTS / "check_env.py", *cmd])
        if rc != 0:
            print("\n环境自检未通过：先按 README「环境准备」处理 FAIL 项，再重跑本命令。")
            return 1
    else:
        print("== [1/3] 环境自检：已跳过 (--skip-env-check) ==")

    # 2) init
    print("\n== [2/3] init (run_pipeline.py) ==", flush=True)
    init_cmd = ["init"]
    for name in INIT_ARGS:
        v = getattr(args, name.replace("-", "_"))
        if v is not None:
            init_cmd += [f"--{name}", v]
    for name in INIT_FLAGS:
        if getattr(args, name.replace("-", "_")):
            init_cmd += [f"--{name}"]
    rc = sh([SCRIPTS / "run_pipeline.py", *init_cmd])
    if rc != 0:
        print("\ninit 失败，见上方报错。")
        return 1

    # 3) 打印 agent 启动指令
    out = Path(args.out_dir).resolve() if args.out_dir else "<out-dir>"
    stages = args.stages or "0,A,B,C1,C2,D"
    print("\n== [3/3] 启动指令 ==", flush=True)
    print(f"""
run 已就绪。把下面这段原样发给编码 agent（Trae 等）即可开工：

---
请执行 cangjie-hmos-auto-case-eval skill 的批处理流水线（已有 app 实现，禁止生成/改写 app 代码）。
配置：{out / "run_config.json"}（单一事实来源，所有文件读写路径以此为准）
范围：stages={stages}（终点为评测报告 eval_report.md + eval_report.html）
纪律：按 SKILL.md「运行契约」执行——每步写 logs/<step>.done 与 manifest.jsonl 审计；
无交互，分叉按"预检→预案"自动决策并登记；Step B 遵守实扫→生成硬约束表；
C1 落盘后过 13 项交付自检闸门（含定位器离线预演）；
C2 设备回归，rerun 与分片规则按 SKILL.md 执行，失败先定性再修；
D 从 report_template.md 模板产出 eval_report.md，并经 gen_html_report.py
自检闸生成 eval_report.html（lint 不通过只许改 md 重跑）。
单步重试超过 2 次仍失败立即停下汇报（不要连续重试）。
---

随时查进度：
  python {SCRIPTS / "run_pipeline.py"} status --out-dir "{out}"
产物位置：feature 文档 / scan 存档 / py_tests 套件 / eval_report.md 与
eval_report.html 均在 {out} 之下。
""")
    return 0


if __name__ == "__main__":
    sys.exit(main())
