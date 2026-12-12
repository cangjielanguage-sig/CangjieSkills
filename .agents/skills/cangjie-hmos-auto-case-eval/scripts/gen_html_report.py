# -*- coding: utf-8 -*-
"""cangjie-hmos-auto-case-eval HTML 报告生成（仅标准库）。

从评测输出目录读取 eval_report.md + run_config.json，生成同目录下的
eval_report.html（单文件自包含，样式与 task1-9 汇总报告一致，
无人工对比环节）。

用法：python gen_html_report.py --out-dir <评测输出目录>
"""
import argparse
import json
import os
import re
import sys

CSS = """
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body { font-family: "Microsoft YaHei", "PingFang SC", "Segoe UI", sans-serif;
    background: #f1f5f9; color: #1e293b; line-height: 1.6; padding: 16px; }
  .page { max-width: 1180px; margin: 0 auto; }
  header.page-head { background: linear-gradient(135deg, #0f172a, #1e3a8a); color: #fff;
    border-radius: 14px; padding: 28px 30px; margin-bottom: 22px; }
  header.page-head h1 { font-size: 26px; margin-bottom: 8px; }
  header.page-head p { color: #cbd5e1; font-size: 14px; }
  section.card { background: #fff; border-radius: 12px; padding: 22px 24px; margin-bottom: 22px;
    box-shadow: 0 1px 4px rgba(15,23,42,.08); }
  h2.sec-title { font-size: 20px; border-left: 5px solid #2563eb; padding-left: 12px; margin-bottom: 14px; }
  .muted { color: #64748b; font-size: 13px; }
  .cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 14px; }
  .ov-card { border: 1px solid #e2e8f0; border-radius: 12px; padding: 16px 18px; background: #f8fafc; }
  .ov-card .t-name { font-weight: 700; font-size: 15px; margin-bottom: 10px; }
  .ov-card .t-name .tk { color: #2563eb; }
  .nums { display: flex; align-items: baseline; justify-content: space-around; gap: 8px; }
  .num-block { text-align: center; }
  .num-block .big { font-size: 34px; font-weight: 800; line-height: 1.15; }
  .num-block .lbl { font-size: 12px; color: #64748b; margin-top: 2px; }
  .lv-g { color: #16a34a; } .lv-o { color: #d97706; } .lv-r { color: #dc2626; }
  .ov-sub { text-align: center; margin-top: 8px; font-size: 12px; color: #64748b; }
  .table-wrap { overflow-x: auto; -webkit-overflow-scrolling: touch; }
  table { width: 100%; border-collapse: collapse; font-size: 13.5px; min-width: 640px; }
  th, td { padding: 8px 10px; border-bottom: 1px solid #e2e8f0; text-align: left; vertical-align: top; white-space: normal; }
  thead th { background: #1e3a8a; color: #fff; font-weight: 600; font-size: 13px; }
  tbody tr:nth-child(even) { background: #f6f8fb; }
  tbody tr:hover { background: #e8eef7; }
  td.c, th.c { text-align: center; }
  .badge { display: inline-block; padding: 2px 10px; border-radius: 999px; font-size: 12.5px;
    font-weight: 700; white-space: nowrap; }
  .b-ok { background: #dcfce7; color: #15803d; border: 1px solid #86efac; }
  .b-fail { background: #fee2e2; color: #b91c1c; border: 1px solid #fca5a5; }
  .b-xfail { background: #ffedd5; color: #c2410c; border: 1px solid #fdba74; }
  .b-manual { background: #ffedd5; color: #c2410c; border: 1px solid #fdba74; }
  ul.concl { padding-left: 22px; font-size: 14px; }
  ul.concl li { margin: 4px 0; }
  footer { text-align: center; color: #64748b; font-size: 12.5px; padding: 18px 8px 30px; line-height: 1.9; }
"""


def parse_tables(md_text):
    """提取 markdown 中全部表格，返回 [(header_cells, [row_cells, ...]), ...]"""
    tables = []
    cur = []
    for line in md_text.splitlines():
        s = line.strip()
        if s.startswith("|") and s.endswith("|"):
            cells = [c.strip() for c in s.strip("|").split("|")]
            if all(re.fullmatch(r":?-{3,}:?", c) for c in cells):
                continue  # 分隔行
            cur.append(cells)
        else:
            if len(cur) >= 2:
                tables.append((cur[0], cur[1:]))
            cur = []
    if len(cur) >= 2:
        tables.append((cur[0], cur[1:]))
    return tables


def classify(result_cell):
    """结果列只分通过/失败/MANUAL；不得用 expectedFailure/skip 改变统计口径。"""
    s = result_cell.upper()
    if "MANUAL" in s or "人工" in s:
        return "manual"
    if "PASS" in s or "通过" in s or "OK" in s:
        return "ok"
    if "FAIL" in s or "失败" in s:
        return "fail"
    return "other"


BADGE = {"ok": ("b-ok", "通过"), "fail": ("b-fail", "失败"),
         "manual": ("b-manual", "MANUAL"), "other": ("b-manual", "其他")}
LEVEL = {True: "lv-g", "mid": "lv-o", False: "lv-r"}


def rate_level(pct):
    if pct >= 80:
        return "lv-g"
    if pct >= 50:
        return "lv-o"
    return "lv-r"


def lint_md(md):
    """报告结构自检：必需小节 + 段落级全角括号配平 + 占位符残留。
    返回问题列表（空 = 通过）。问题存在时拒绝生成 HTML。"""
    problems = []
    required = ["## 用例结果总表", "## 耗时汇总", "## 执行环境", "## 结论"]
    for h in required:
        if h not in md:
            problems.append("缺少必需小节: %s" % h)
    if "## 用例结果总表" in md and "| 结果" not in md:
        problems.append("用例结果总表缺少 结果 列")
    for i, p in enumerate(md.split("\n\n"), 1):
        if p.count("（") != p.count("）"):
            head = " ".join(p.strip().split())[:50]
            problems.append("第%d段全角括号不配平: %s" % (i, head))
    if "【" in md or "】" in md:
        problems.append("存在未替换的【】占位符")
    return problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", required=True)
    args = ap.parse_args()
    out_dir = os.path.abspath(args.out_dir)
    md_path = os.path.join(out_dir, "eval_report.md")
    cfg_path = os.path.join(out_dir, "run_config.json")
    if not os.path.exists(md_path):
        sys.exit("未找到 %s" % md_path)
    md = open(md_path, encoding="utf-8").read()
    problems = lint_md(md)
    if problems:
        sys.exit("报告自检未通过，先修复 eval_report.md 再重新生成 HTML：\n  - "
                 + "\n  - ".join(problems))
    cfg = {}
    if os.path.exists(cfg_path):
        cfg = json.load(open(cfg_path, encoding="utf-8"))

    title_m = re.search(r"^#\s+(.+)$", md, re.M)
    title = title_m.group(1).strip() if title_m else "%s cangjie-hmos-auto-case-eval 评测报告" % cfg.get("app", "")
    tables = parse_tables(md)

    # 用例表：表头含 结果
    case_tbl = next((t for t in tables if any("结果" in h for h in t[0])), None)
    # 耗时表：表头含 阶段
    time_tbl = next((t for t in tables if any("阶段" in h for h in t[0])), None)
    # 失败用例分析表：表头含 预期行为 或 失败原因
    fa_tbl = next((t for t in tables
                   if any("预期行为" in h or "失败原因" in h for h in t[0])), None)

    counts = {"ok": 0, "fail": 0, "manual": 0, "other": 0}
    case_rows = []
    if case_tbl:
        id_i = next((i for i, h in enumerate(case_tbl[0]) if h == "ID" or "用例" in h or h == "编号"), 0)
        res_i = next(i for i, h in enumerate(case_tbl[0]) if "结果" in h)
        for row in case_tbl[1]:
            row = row + [""] * (len(case_tbl[0]) - len(row))
            cls = classify(row[res_i])
            counts[cls] += 1
            case_rows.append((row, cls, res_i))
    total = sum(counts.values())
    eff_total = total - counts["manual"]
    passed = counts["ok"]
    pct = round(passed * 100.0 / eff_total, 1) if eff_total else 0.0

    # 总耗时：耗时表"总计"行
    total_time = ""
    if time_tbl:
        for row in time_tbl[1]:
            row = row + [""] * (len(time_tbl[0]) - len(row))
            if "总计" in row[0]:
                total_time = row[1]
                break

    # 结论区 bullets（## 结论 小节下的 - 行）
    concl = []
    m = re.search(r"##\s*结论(.*?)(?=\n## |\Z)", md, re.S)
    if m:
        concl = [x.strip().lstrip("-").strip() for x in m.group(1).splitlines()
                 if x.strip().startswith("-")]

    app = cfg.get("app", "")
    bundle = cfg.get("bundle", "")

    def esc(s):
        return (s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))

    H = ['<!DOCTYPE html><html lang="zh-CN"><head><meta charset="UTF-8">']
    H.append('<meta name="viewport" content="width=device-width, initial-scale=1.0">')
    H.append('<title>%s</title><style>%s</style></head><body><div class="page">' % (esc(title), CSS))
    H.append('<header class="page-head"><h1>%s</h1>' % esc(title))
    H.append('<p>app: %s · bundle: %s</p></header>'
             % (esc(app), esc(bundle)))

    # 动态小节编号
    sec_no = 1

    def sec(title_text):
        nonlocal sec_no
        H.append('<section class="card"><h2 class="sec-title">%d. %s</h2>'
                 % (sec_no, esc(title_text)))
        sec_no += 1

    # 1 结果总览
    sec("结果总览")
    H.append('<p class="muted" style="margin-bottom:14px">通过率 = 通过 ÷ 全部已执行用例'
             '（spec 场景与 EXTRA 用例均计入；MANUAL 未执行，不计入分母）。'
             '颜色：绿 ≥80%、橙 50~79%、红 &lt;50%。</p>')
    H.append('<div class="cards"><div class="ov-card">')
    H.append('<div class="t-name"><span class="tk">%s</span> %s</div>' % (esc(app), esc(title.split(" ", 1)[-1] if " " in title else "")))
    H.append('<div class="nums"><div class="num-block"><div class="big %s">%.1f%%</div>'
             '<div class="lbl">自动化通过率</div></div></div>' % (rate_level(pct), pct))
    H.append('<div class="ov-sub">%d / %d 条用例' % (passed, eff_total))
    if counts["manual"]:
        H.append(' · %d 条 MANUAL（不计入通过率）' % counts["manual"])
    if counts["fail"]:
        H.append(' · %d 条失败' % counts["fail"])
    if total_time:
        H.append(' · 总耗时 %s' % esc(total_time))
    H.append('</div></div></div></section>')

    # 2 用例结果总表
    sec("用例结果总表")
    H.append('<div class="table-wrap"><table><thead><tr>')
    if case_tbl:
        for h in case_tbl[0]:
            H.append('<th%s>%s</th>' % (' class="c"' if h in ("ID", "结果") else "", esc(h)))
        H.append('</tr></thead><tbody>')
        for row, cls, res_i in case_rows:
            H.append("<tr>")
            for i, cell in enumerate(row):
                if i == res_i:
                    b, label = BADGE[cls]
                    H.append('<td class="c"><span class="badge %s">%s</span></td>' % (b, label))
                else:
                    H.append("<td>%s</td>" % esc(cell))
            H.append("</tr>")
    H.append("</tbody></table></div></section>")

    # ③ 失败用例分析（仅有失败用例时输出；空则省略小节）
    if counts["fail"] or fa_tbl:
        sec("失败用例分析")
        if fa_tbl:
            H.append('<p class="muted" style="margin-bottom:10px">每条失败用例的'
                     '预期行为 / 实际行为 / 证据 / 失败原因判定。</p>')
            H.append('<div class="table-wrap"><table><thead><tr>')
            for h in fa_tbl[0]:
                H.append("<th>%s</th>" % esc(h))
            H.append("</tr></thead><tbody>")
            for row in fa_tbl[1]:
                row = row + [""] * (len(fa_tbl[0]) - len(row))
                H.append("<tr>%s</tr>" % "".join("<td>%s</td>" % esc(c) for c in row))
            H.append("</tbody></table></div>")
        else:
            H.append('<p class="muted">报告未提供失败用例分析数据，见 eval_report.md。</p>')
        H.append("</section>")

    # 4 结论要点
    sec("结论要点")
    if concl:
        H.append('<ul class="concl">%s</ul>' % "".join("<li>%s</li>" % esc(c) for c in concl))
    else:
        H.append('<p class="muted">见 eval_report.md。</p>')
    H.append("</section>")

    # 5 耗时汇总
    sec("耗时汇总")
    if time_tbl:
        H.append('<div class="table-wrap"><table><thead><tr>')
        for h in time_tbl[0]:
            H.append("<th>%s</th>" % esc(h))
        H.append("</tr></thead><tbody>")
        for row in time_tbl[1]:
            row = row + [""] * (len(time_tbl[0]) - len(row))
            H.append("<tr>%s</tr>" % "".join("<td>%s</td>" % esc(c) for c in row))
        H.append("</tbody></table></div>")
    else:
        H.append('<p class="muted">无耗时数据。</p>')
    H.append("</section>")

    H.append('<footer>cangjie-hmos-auto-case-eval 自动生成 · 数据来源 eval_report.md / run_config.json · '
             '生成日期见报告标题</footer>')
    H.append("</div></body></html>")

    out = os.path.join(out_dir, "eval_report.html")
    open(out, "w", encoding="utf-8").write("\n".join(H))
    print("HTML 报告已生成: %s" % out)


if __name__ == "__main__":
    main()
