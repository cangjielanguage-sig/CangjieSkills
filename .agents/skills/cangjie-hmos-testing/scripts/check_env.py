# -*- coding: utf-8 -*-
"""cangjie-hmos-auto-case-eval 环境一键自检（新设备一次性验证）。

合并 SKILL.md Phase -1 P1 的自检清单：
  1. DevEco 根目录有效（jbr / sdk 子目录存在）
  2. JAVA_HOME 指向 DevEco jbr（bin/java.exe 可用）
  3. hdc 可定位（HDC_PATH 或 <DEVECO>/sdk/.../toolchains/hdc.exe）且能列出设备
     - 附带两条实测陷阱检查：HDC_PATH 必须是文件不是目录；hypium 只认 PATH 里的 hdc
  4. Python 3.12 + hypium + PIL 可导入（hypium 只装得上 3.12）
  5. ohpm -v（会话内联 HARMONYOS_COMMANDLINE_HOME 后）
  6. hvigorw.bat -v（可选：传入 --repo <ArkTS工程根> 才检查）

用法：
  python check_env.py [--deveco <DevEco安装根目录>] [--repo <ArkTS工程根>]
  全部必要项通过退出码 0；任一 FAIL 退出码 1；WARN/SKIP 不影响退出码。

不写入任何文件，纯只读检查。
"""
import argparse
import os
import subprocess
import sys
from pathlib import Path


def run(cmd, cwd=None, env=None, timeout=60):
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True,
                           timeout=timeout, shell=(os.name == "nt"), env=env)
        return r.returncode, ((r.stdout or "") + (r.stderr or "")).strip()
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


class Report:
    def __init__(self):
        self.rows = []

    def add(self, state, name, detail=""):
        self.rows.append((state, name, detail))
        mark = {"PASS": "[PASS]", "FAIL": "[FAIL]", "WARN": "[WARN]", "SKIP": "[SKIP]"}[state]
        print(f"{mark} {name}" + (f"\n       {detail}" if detail else ""))

    def summary(self):
        fails = [r for r in self.rows if r[0] == "FAIL"]
        warns = [r for r in self.rows if r[0] == "WARN"]
        skips = [r for r in self.rows if r[0] == "SKIP"]
        print("\n========== 汇总 ==========")
        print(f"PASS {len(self.rows) - len(fails) - len(skips)} | FAIL {len(fails)} | "
              f"WARN {len(warns)} | SKIP {len(skips)}")
        if fails:
            print("环境未就绪，先处理以上 FAIL 项")
        elif warns:
            print("环境可用，但建议处理 WARN 项（不影响流水线启动）")
        else:
            print("环境就绪 ✓")
        return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--deveco", default=None,
                    help="DevEco Studio 安装根目录；缺省读 HARMONYOS_COMMANDLINE_HOME")
    ap.add_argument("--repo", default=None,
                    help="（可选）ArkTS 工程根，用于检查 hvigorw 构建链")
    args = ap.parse_args()
    rep = Report()

    # ---- 1. DevEco 根目录 ----
    deveco = Path(args.deveco or os.environ.get("HARMONYOS_COMMANDLINE_HOME") or "")
    if not deveco.is_dir():
        rep.add("FAIL", "DevEco 根目录",
                f"未找到有效目录（--deveco / HARMONYOS_COMMANDLINE_HOME = '{deveco}'）。"
                "注意：用户级 HARMONYOS_COMMANDLINE_HOME 可能是未替换的占位符，"
                "请用 --deveco 显式传入 DevEco Studio 安装根目录")
        return rep.summary()
    missing = [d for d in ("jbr", "sdk") if not (deveco / d).is_dir()]
    if missing:
        rep.add("FAIL", "DevEco 根目录", f"{deveco} 缺少子目录: {missing}")
        return rep.summary()
    rep.add("PASS", "DevEco 根目录", str(deveco))

    # ---- 2. JAVA_HOME → jbr ----
    jh = os.environ.get("JAVA_HOME", "")
    jbr = deveco / "jbr"
    if not jh:
        rep.add("FAIL", "JAVA_HOME", "未设置；应指向 <DEVECO>\\jbr")
    else:
        java = Path(jh) / "bin" / ("java.exe" if os.name == "nt" else "java")
        if java.is_file():
            note = "" if Path(jh).resolve() == jbr.resolve() else f"（与 <DEVECO>\\jbr 不一致：{jbr}）"
            rep.add("PASS" if not note else "WARN", "JAVA_HOME", f"{jh} {note}".strip())
        else:
            rep.add("FAIL", "JAVA_HOME", f"{jh} 下未找到 bin/java.exe")

    # ---- 3. hdc ----
    hdc = None
    hp = os.environ.get("HDC_PATH", "")
    if hp:
        p = Path(hp)
        if p.is_file():
            hdc = p
        elif p.is_dir() and (p / "hdc.exe").is_file():
            hdc = p / "hdc.exe"
            rep.add("WARN", "HDC_PATH 指向目录",
                    "实测教训：HDC_PATH 必须是 hdc.exe 文件全路径，目录会 PermissionError；"
                    f"本次已自动改用 {hdc}")
        else:
            rep.add("WARN", "HDC_PATH 无效", f"{hp} 既不是文件也不是含 hdc.exe 的目录，改用 SDK 内置 hdc")
    if hdc is None:
        cand = deveco / "sdk" / "default" / "openharmony" / "toolchains" / \
            ("hdc.exe" if os.name == "nt" else "hdc")
        if cand.is_file():
            hdc = cand
        else:
            rep.add("FAIL", "hdc 定位", f"未找到 hdc：既无有效 HDC_PATH，{cand} 也不存在")
    if hdc is not None:
        code, out = run([str(hdc), "list", "targets"])
        targets = [l for l in out.splitlines() if l.strip() and "Message" not in l]
        if code == 0:
            rep.add("PASS", "hdc 可用", f"{hdc}；在线设备: {targets or '无（启动模拟器或连真机后重查）'}")
            if not targets:
                rep.add("WARN", "设备在线", "当前无在线设备；设备步骤前需启动模拟器/连接真机")
        else:
            rep.add("FAIL", "hdc 可用", f"执行失败: {out[:200]}")
        # hypium 只认 PATH 里的 hdc
        path_dirs = os.environ.get("PATH", "").split(os.pathsep)
        if not any((Path(d) / hdc.name).is_file() for d in path_dirs if d):
            rep.add("WARN", "hdc 不在 PATH",
                    "hypium 用 shutil.which('hdc') 只认 PATH；跑用例的会话需把 "
                    f"{hdc.parent} 加入 PATH（或复制 hdc.exe 进已在 PATH 的目录）")

    # ---- 4. Python 3.12 + 依赖 ----
    code, out = run(["py", "-3.12", "-c", "import hypium, PIL; print('OK')"])
    if code == 0 and "OK" in out:
        rep.add("PASS", "Python 3.12 + hypium + PIL")
    else:
        rep.add("FAIL", "Python 3.12 + hypium + PIL",
                f"py -3.12 导入失败: {out[:200]}；安装: py -3.12 -m pip install hypium pillow")

    # ---- 5/6. ohpm / hvigorw（DevEco tools 目录定位 + 会话内联 HARMONYOS_COMMANDLINE_HOME）----
    env = dict(os.environ, HARMONYOS_COMMANDLINE_HOME=str(deveco))
    ohpm = deveco / "tools" / "ohpm" / "bin" / ("ohpm.bat" if os.name == "nt" else "ohpm")
    if not ohpm.is_file():
        ohpm = None
        rep.add("FAIL", "ohpm 定位", f"{deveco / 'tools' / 'ohpm' / 'bin'} 下未找到 ohpm")
    if ohpm is not None:
        code, out = run([str(ohpm), "-v"], env=env)
        rep.add("PASS" if code == 0 else "FAIL", "ohpm",
                f"ohpm -v {'OK' if code == 0 else '失败: ' + out[:150]}")
        if not any((Path(d) / ohpm.name).is_file()
                   for d in os.environ.get("PATH", "").split(os.pathsep) if d):
            rep.add("WARN", "ohpm 不在 PATH",
                    f"构建会话请用全路径 {ohpm} 或把 {ohpm.parent} 加入 PATH")

    repo = Path(args.repo) if args.repo else None
    hvigorw = deveco / "tools" / "hvigor" / "bin" / ("hvigorw.bat" if os.name == "nt" else "hvigorw")
    if not repo:
        rep.add("SKIP", "hvigorw 构建链", "未传 --repo <ArkTS工程根>；构建前请补检")
    elif not hvigorw.is_file():
        rep.add("FAIL", "hvigorw 构建链", f"{hvigorw} 不存在")
    else:
        code, out = run([str(hvigorw), "-v"], cwd=str(repo), env=env, timeout=180)
        rep.add("PASS" if code == 0 else "FAIL", "hvigorw 构建链",
                f"hvigorw -v（cwd={repo.name}）{'OK' if code == 0 else '失败: ' + out[:200]}")
    return rep.summary()


if __name__ == "__main__":
    sys.exit(main())
