---
name: "cangjie-hmos-auto-case-eval"
description: "Spec-first test generation AND evaluation for EXISTING HarmonyOS apps (no app code generation). Builds the as-is repo, installs on device, generates atomic unittest cases from spec only, runs them on-device and produces an evaluation report. Invoke when user provides an app repo + spec and wants 测试用例生成/真机评测/输出评测报告 (spec-first eval, 已有app测试流水线)."
---

# Spec-First 测试生成与评测流水线（已有 App 实现，零代码生成）

全链路：**Step 0** 构建仓库中**已有的** app 实现 → 安装 → 启动 → 入场探针，
**Step A** 从 spec 生成原子 Scenario feature 文档，**Step B** 设备实扫实例化锚点，
**Step C1** 生成原子化 unittest 用例，**Step C2** 真机回归执行，
**Step D** 生成 **评测报告**（默认必跑）。

两条铁律：

1. **不生成 app 代码**：被测实现就是仓库现状，Step 0 只做 构建/安装/启动/验证。
   禁止让任何模型改写、补全、重写 app 源码——发现实现与 spec 不符时，
   正确动作是**登记缺陷候选**（见 Step D），而不是修代码。
2. **终点是评测报告**：stages 默认 `0,A,B,C1,C2,D`，`D` 产出评测报告才算运行结束。
   生成的用例套件就是最终评测件，报告以真机执行结果为准。

核心纪律：**期望只来自 spec 文本**，设备实扫仅用于
实例化定位器，不反推期望——用例才有判别力（能暴露"实现没有的东西"）。

## 目录布局（每次运行）

```
<out-dir>/                     # 如 results/<app>_spec_eval/
  run_config.json              # 单一事实来源（init 时固定）
  logs/                        # <step-id>.done + manifest.jsonl + 构建日志
  scan/                        # Step B 的 dumpLayout 存档
  <app>_spec_features.md       # Step A+B 产出
  hypium_<app>_spec_eval/py_tests/   # Step C1 用例包
  eval_report.md               # Step D 评测报告
```

## Step 0：构建已有实现（0a 登记 → 0b 构建 → 0c 安装启动）

- **0a**：确认 repo 已含可构建实现（读 AppScope/module.json5、入口 Ability）。
  登记"已有产物"决策进 manifest——**此步没有任何模型生成动作**。
  设备决策按"预检→预案"：模拟器不可用则探测真机，真机需 signed HAP
  （构建时置优先签名开关），在 manifest 登记决策与理由。
  **签名材料预检**（真机才需要）：解析 repo 的 build-profile.json5 signingConfigs，
  校验 material 里 certpath/profile/storeFile 三个文件都存在——
  齐 → 全自动继续；缺 → **立即停下**提示用户做一次性 IDE 自动签名
  （Project Structure → Signing Configs 勾 Automatically generate signature），
  不要等构建跑到一半才报签名错。模拟器不需要签名，跳过预检。
- **0b**：`ohpm install` → `hvigorw assembleHap`。构建日志存 `logs/`，
  HAP 实际路径回填 manifest。
- **0c**：`hdc install -r` → `aa start` → `uitest dumpLayout` 验证界面真实渲染
  （入场探针：标题/核心控件文本在场），dump 存 `logs/`。

**构建排障顺序**（历史踩坑，按此顺序查）：

1. **系统更新**：宿主机刚打过的 OS 更新可能替换系统 C 运行库，
   导致之前正常的工具链（构建调度器/编译器）启动即崩。先让用户重启/回滚更新再排查代码。
2. **仓颉/插件环境开关**：构建框架对原生语言插件有启用开关，要求 SDK 路径
   环境变量指向含包描述文件（`oh-uni-package.json`）的目录，否则 schema 校验
   走删除分支，表现为"某配置项 propertyNames 校验失败"。
   同时注意 Node 模块按 realpath 解析，junction 目录需可被 require 解析到。
3. 编译器崩溃先做最小复现（单文件直编）再二分定位是逻辑代码还是宏展开路径。

## Step A：spec → 原子 Scenario（纯 spec，自动过闸）

- 拆解原则：量词展开、名词实例化、组合链显式化、visited 含起点、**不外推**
  （spec 没提的功能一律不生成 Scenario，写进不外推清单）。
- 产出 `"<app>_spec_features.md"`：Scenario 全集 + spec↔Scenario 溯源表。
- 每条 Scenario 带 Given/When/Then + 锚点（预期控件/文本），标注"预期值，待 Step B 实例化"。
- **自动化可测性标记**：拆解时逐条判断能否被 uitest 驱动 + dump 断言。
  以下类别标 `MANUAL`（自动化不可测，留给用户人工测）：
  1. 设备形态/系统状态类：横竖屏切换、折叠屏展开、分屏、系统亮度/音量等
     （spec 里"支持 XX 设备/XX 状态下正常显示"均属此类）
  2. 依赖真实外界输入：GPS 定位、相机/AR 实拍、传感器（摇晃/重力）、
     蓝牙/网络环境切换、通话/短信
  3. 纯视觉/主观效果："动画平滑""过渡自然""高保真显示"——
     dump 只能断言状态变化，无法断言主观观感（若该 feature 同时含
     可断言的状态变化，只把主观部分标 MANUAL）
  4. 系统权限弹窗之后的真实授权链路（弹窗本身可自动点，授权后的
     数据流依赖系统环境）
- MANUAL 条目要求：在 feature 文档标 `MANUAL` + 写明不可自动化原因 +
  给出建议的人工测试步骤；**不为凑数强行生成自动化用例**。
- 溯源表里 MANUAL 条目映射到"人工测试清单"而非 test method。

## Step B：设备实扫锚点实例化

- 用 `uitest uiInput click/swipe` 驱动 + `uitest dumpLayout` 取证，
  每个动作后的 dump 存 `scan/`，锚点结论回填 feature 文档"实扫实例化区"。
- 每条 Scenario 必须有锚点结论（找到 / 未找到）；
  **未找到 → 缺陷候选（EX 编号）登记**，不是失败也不是阻塞。
- **MANUAL 条目跳过实扫**（横竖屏/定位/相机等无法在当前姿态下取证），
  在 feature 文档实扫区标注 `MANUAL（留人工）`，不产生 EX 编号。
- EXTRA 区登记实扫新发现（spec 外字段、缺陷候选、非 app 功能的系统控件等）。

## Step C1：生成 unittest 用例包 + 13 项自检闸门

- 产出 `hypium_<app>_spec_eval/py_tests/{__init__.py, labels.py, helpers.py, spec1_test.py}`。
- **1 Scenario = 1 test method**（MANUAL Scenario 除外），命名 `test_sNN_<slug>`。
- 断言纪律（历史踩坑沉淀，全部为硬约束）：
  1. **不硬编码具体值**：app 每次渲染的数据（评分/颜色/干支等）会变，
     断言"格式合法 + 在场"（正则形态），绝不 assertEqual 具体业务值。
  2. **长文本断言按字符总数计**：不要用"连续 N 个汉字"的正则——
     标点（「」·，。）会打断连续段导致误报；统计满足区间的字符个数。
  3. **下拉选择有滚轮回弹偏移**：点击选项后选中值可能偏一格，
     断言"非默认 + 格式合法"，由 helper 返回实际生效值。
  4. **dump 文件必须显式落本机路径**：`hdc file recv` 第二参数是本机路径，
     别把设备路径当本地路径 open；每次 dump 前先删本地旧文件防脏读，
     recv 后校验文件存在再解析。
  5. **锚点归属验证**：系统状态栏/桌面控件的 text/description 可能伪装成
     app 提示（如时钟长按提示）；定位锚点前核对节点属于 app 的窗口层级。
  6. **页面导航用 app 内按钮**：Back 键可能直接退出 app（无返回栈）；
     用例里回退页面优先点 app 内的返回/重新测算类按钮，重启 app 作兜底。
  7. **用例相互独立**：每个用例开始前先"确保回到起始页"
     （结果页→点重测按钮→表单页；失败则 force-stop + 重启兜底）。
  8. **断言消息带实测值 repr**：失败时能直接看到实际页面文本。
  9. **spec 功能缺失仍按正常失败处理**：保留来自 spec 的正常断言，并关联缺陷候选
     编号；禁止使用 `@unittest.expectedFailure`、`@unittest.skip` 或等效机制把
     app 缺陷转换成测试通过、预期失败或未执行。已知缺陷只在报告中分类，不改变
     unittest 的原始执行结果。
- **13 项自检闸门**：写 `logs/c1_selfcheck.py`（单一脚本整合全部检查）并跑过
  才算 C1 完成。检查项：4 个必需文件齐全、py_compile 通过、
  method 数与 Scenario 一一对应（**MANUAL 条目除外**，但必须出现在
  labels 的 MANUAL 清单里）、spec 条目全映射（自动化 method + MANUAL 清单
  两部分合起来覆盖全部 spec 条目）、断言带 repr、无外推关键词、EXTRA 已登记、
  helpers 仅依赖标准库、dump 证据存档齐、无 expectedFailure/skip 掩盖 app 缺陷、
  关键锚点已写入 feature 文档、run_config 指向用例包与 spec、
  **定位器预演（第 13 项，见下）**。
- **第 13 项闸门——定位器离线预演**（零成本拦截"用例侧定位器 bug"，
  避免整轮真机回归白跑）：从 `spec1_test.py` 提取每个 method 的定位字面量
  （文本锚点、正则的固定段），在 `scan/*.json` 与 `logs/step0_launch_dump.json`
  的 dump 文本**并集**中查找；某 method 的字面量在全部存档 dump 中均不命中
  → 闸门 FAIL，必须修正口径后重跑闸门。动态拼接/正则前缀形态的定位器
  可进脚本内白名单豁免，但须注明其证据来源 dump 文件名。
  （动机：历史上 3 个 task 的定位器口径错都是在数分钟一轮的真机回归才暴露，
  纯离线比对本可在 C1 阶段拦下。）

## Step C2：真机回归执行

- 执行：`python -m unittest spec1_test -v`（py_tests 目录下，后台运行，
  全程真机驱动预计数十分钟）。失败先看日志：0 tests = 环境错（修 helper 再跑）；
  有 failures = 逐条定性，区分**用例 bug**（修断言重跑该用例）与
  **app 缺陷**（进报告）。
- **rerun 硬规则——只重跑受影响用例**：失败定性为用例 bug 并修复后，
  用 `python -m unittest spec1_test.<Class>.test_sNN_<slug> -v` 单跑该用例验证，
  **禁止整轮全量重跑**（历史教训：1 条断言口径误判触发多轮全量回归，
  单 task 多烧 20+ 分钟）。最终统计 = 各轮结果合并（每用例取最终一轮结果），
  报告登记各轮耗时与修复说明。
- **分片回归**（用例 ≥ 20 条或预估回归 > 20 分钟时启用）：起两个模拟器实例
  （如 127.0.0.1:5555 / 5557），按 labels 分组或 `unittest -k` 前缀把用例分两片
  并行执行；helpers 须经 `HDC_TARGET` 环境变量选择设备（缺省回退 run_config
  的 device），分片间用例不得共享持久化状态。报告"执行环境"小节须登记
  分片设备与各分片用例数。

## Step D：生成评测报告（默认必跑）

- 产出 `eval_report.md`：**先复制模板**
  `<skill目录>/scripts/report_template.md`（即本 SKILL.md 所在目录的 scripts/
  report_template.md）到输出目录改名 eval_report.md，逐项替换【】占位符，
  禁止自由发挥句式或删改固定句（含括号的口径句是完整句，不许截断折行）；
  模板没有的小节可追加，模板已有的小节不许改名。必须包含：
  1. **用例总表**：用例名 | 对应 feature | 测试内容 | 断言要点（含实测值示例）| 结果。
     **必须列出全部用例**——spec 场景用例与非 spec 的 EXTRA 用例都在表内、都计入
     通过率，不许只列 spec 相关条目。结果列只写 **通过 / 失败 / MANUAL** 三种值：
     报告不使用"预期失败/意外失败"口径；所有未满足 spec 断言的已执行用例均记为
     **失败**，缺陷归属由失败用例分析说明，不得通过测试装饰器改变统计口径。
  2. **通过率**：通过数 ÷ 全部已执行用例数（spec 场景 + EXTRA 用例均计入分母）；
     MANUAL 未执行不计入分母，但须单独列出（见第 5 条）。
  3. **失败用例分析**：每条失败用例一小节，**必须详细说明为什么失败**，包含：
     ① 预期行为（spec 依据，引用 feature 编号）② 实际行为（页面呈现了什么/
     缺了什么，引用实测值）③ 证据（dump 文件名 + 复现操作步骤）④ 失败原因判定
     （app 缺陷 EX-xx / 用例侧问题 / 环境问题，说明判定依据）。不许只写
     "无响应""未找到"一笔带过。
  4. **耗时汇总**：总耗时 + 各阶段（0/A/B/C1/C2/D）分别耗时，来源为各步 done 标记的 elapsed
  5. **人工测试清单**：全部 MANUAL 条目（feature 编号 | 内容 | 不可自动化原因 |
     建议人工测试步骤）——明确说明"这些不在自动回归覆盖内，需用户人工验证"，
     通过率统计也不包含它们
  6. **执行环境**：设备、HAP 时间戳、总耗时
  7. **结论与建议**：给 app 开发侧的修复建议
  （EX 缺陷编号只出现在失败用例分析的判定列与 spec_features 的 EXTRA 区，
  报告不单设"缺陷候选"章节）
- 失败用例若复测通过（app 已修复或用例修正）→ 提醒更新锚点与 spec_features 判定。
- **HTML 报告**：md 报告写完后运行
  `python <skill目录>/scripts/gen_html_report.py --out-dir <评测输出目录>`，
  从 eval_report.md + run_config.json 生成同目录 `eval_report.html`
  （样式与 task1-9 汇总报告一致：总览卡/用例表带徽章/**失败用例分析**/
  耗时汇总；无人工对比环节；结果徽章同 md 口径——只区分 通过/失败/MANUAL；
  报告不带"零代码生成"之类口径描述）。
  脚本内置**报告自检闸**：必需小节缺失 / 段落级全角括号不配平 / 【】占位符
  残留 → 直接拒绝生成并逐条列出问题。
- HTML 生成失败时，D 阶段必须保持 pending；记录错误后修复 `eval_report.md` 并重跑，
  不得将失败降级为警告后继续完成流水线。
- **闸门铁律（防绕过）**：
  1. lint 失败 = 修复 eval_report.md 后重跑 gen 脚本，直到 lint 通过、
     eval_report.html 实际生成成功为止；"登记一次失败就跳过"不算完成。
  2. 只许改 md 过闸，**禁止**修改 gen_html_report.py / report_template.md、
     删除检查项或手写 eval_report.html 来绕过。
  3. D 阶段完成定义 = eval_report.md 与 eval_report.html 双双存在且 html
     由脚本生成成功；manifest 登记以此为准，登记后本次运行结束。

## 运行契约

1. `run_config.json` 是配置单一来源；agent 不得在配置外新建约定路径。
2. 每步完成写 `logs/<step-id>.done`（含 `elapsed` 秒数）+ manifest.jsonl 追加审计行，
   供 Step D 汇总各阶段耗时。
3. 无交互闸：默认全自动（预检→预案自动决策并登记）；仅 require_approval=true 时等待用户。
4. 用户要求"卡住要说"：单步重试超过 2 次仍失败，立即停下汇报当前状态、
   已排除的原因、下一步选项——不要闷头连试。
5. 重入自恢复：先查 done 标记，从第一个 pending 步继续。

## 内置资源

- 初始化与阶段状态以 `<skill目录>/scripts/run_pipeline.py` 为准；不要依赖其他项目的
  `results/` 目录、会话 memory 或未随本 Skill 发布的实例产物。
- Step D 必须使用 `<skill目录>/scripts/report_template.md` 和
  `<skill目录>/scripts/gen_html_report.py`；二者是报告格式与自检规则的唯一来源。
