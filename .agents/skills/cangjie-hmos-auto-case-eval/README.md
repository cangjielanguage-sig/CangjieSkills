# cangjie-hmos-auto-case-eval

面向**已有 HarmonyOS app 实现**的自动化评测流水线：输入 app 源码与需求文档
（spec），自动完成 **测试用例生成 → 设备安装执行 → 评测报告输出**。

流水线不生成、不修改 app 代码（被测实现即仓库现状），回答的核心问题是：
**spec 中的每条功能，app 是否已实现、行为是否正确。**

## 产出物

| 产出 | 位置 | 说明 |
|---|---|---|
| **评测报告** | `<out-dir>/eval_report.md` + `eval_report.html` | 用例通过率、每条失败的原因分析（预期 vs 实际 + 证据）、各阶段耗时、给开发侧的修复建议。HTML 可直接用浏览器打开 |
| 可复跑的测试用例 | `<out-dir>/hypium_*/py_tests/` | 1 条 spec 功能 = 1 个 test method，可随时通过 `python -m unittest` 重跑 |
| 实扫证据 | `<out-dir>/scan/*.json` | 每条功能在真机/模拟器上的页面结构存档，失败分析的证据来源 |
| 缺陷编号 | EX-01 / EX-02 … | spec 要求但 app 未实现或实现错误的功能条目，附复现路径 |

## 流水线步骤（共 8 步，全自动执行）

```
0a 登记 → 0b 构建 HAP → 0c 安装启动 → A 拆解 spec
→ B 设备实扫取证 → C1 生成用例(13项自检闸门) → C2 设备回归 → D 评测报告
```

流程无需人工值守：构建失败时按预置排障顺序自动排查；spec 已定义但 app
未实现的功能登记为缺陷候选后继续执行，不中断流水线；无法自动化的条目
（相机实拍、GPS、主观动效等）自动归入"人工测试清单"留待人工验证；
单步重试超过 2 次时停止执行并向用户汇报。

## 环境准备

### 前置软件

- DevEco Studio（含 HarmonyOS SDK），记下其**安装根目录**（下文称 `<DEVECO>`，即含 `jbr`、`sdk` 子目录的那层）
- Python 3.8+（脚本仅依赖标准库），且执行回归的 Python 环境需可 `import hypium` 与 `PIL`
- 一台在线设备：模拟器或真机均可（真机需签名材料；模拟器镜像 API 版本需 ≥ app 的 compatibleSdkVersion）

### 环境变量（check_env.py 按下表逐项检查）

| 变量 | 指向 | 缺省行为 |
|---|---|---|
| `HARMONYOS_COMMANDLINE_HOME` | `<DEVECO>` 安装根目录 | 也可不设变量，启动脚本时用 `--deveco <路径>` 显式传入。**注意检查是否残留安装器的占位符**（如 `D:\path\to\commandlinetools`），占位符会导致自检 FAIL |
| `JAVA_HOME` | `<DEVECO>\jbr` | 未设置会 FAIL；DevEco 自带 jbr，直接指过去即可，无需另装 JDK |
| `HDC_PATH` | **hdc.exe 文件全路径**（如 `<DEVECO>\sdk\default\openharmony\toolchains\hdc.exe`） | 不设也可以：只要 hdc 在 PATH，或 SDK 内置 hdc 能被自动定位。**实测陷阱：此变量必须是文件路径，填目录会 PermissionError**；另外 hypium 框架只认 PATH 里的 hdc，仅设 HDC_PATH 不够 |
| `ohpm` | 无需变量 | 在 PATH 或 `<DEVECO>\tools\ohpm\bin` 自动定位，未进 PATH 仅 WARN 不拦截 |
| 设备 | 无需变量 | 预检阶段 `hdc list targets` 自动探测；无在线设备时 init 仍可通过，设备步骤前再上线即可 |

### 配置示例（PowerShell，一次性写入用户级，重开终端生效）

```powershell
setx HARMONYOS_COMMANDLINE_HOME "D:\DevEco Studio\software\DevEco Studio"
setx JAVA_HOME "D:\DevEco Studio\software\DevEco Studio\jbr"
setx HDC_PATH "D:\DevEco Studio\software\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
```

（路径按本机实际安装位置调整；`HDC_PATH` 的 toolchains 子路径以 `sdk\default\openharmony\toolchains\hdc.exe` 存在为准。）

### 自检与排障

- `check_env.py` 已并入 start.py 自动执行，也可单独运行：`python <skill目录>/scripts/check_env.py --deveco <DEVECO> --repo <app仓库>`，输出 PASS/FAIL/WARN 逐项结论
- 任一 FAIL 会拦截 start.py 启动，按提示处理；WARN 不拦截但建议处理（如把 ohpm\bin 加入 PATH）
- 环境变量 `HARMONYOS_COMMANDLINE_HOME` 与 `--deveco` 同时存在时，`--deveco` 优先，适合临时切换 SDK 版本

## 执行方式

### 方式一（推荐）：向 agent 下发提示词

复制以下模板，替换路径参数后发给编码 agent：

```text
请使用 cangjie-hmos-auto-case-eval skill 对指定 HarmonyOS app 做完整自动化评测：
- spec（需求文档）：myapp\feature.md
- 被测 app 仓库（可构建的源码目录）：myapp
- 评测输出目录：myapp\results\myapp_spec_eval
- 设备（可选）：省略此行则自动探测在线设备；如需指定填 hdc 目标，
  模拟器为 127.0.0.1:555x，真机为序列号

严格按 SKILL.md 的 stages 0/A/B/C1/C2/D 全流程执行，直到产出
eval_report.md 和 eval_report.html。单步重试超过 2 次立即停下汇报，
不要连续重试。
```

参数说明：

| 参数 | 含义 | 填写方式 |
|---|---|---|
| **spec** | 需求/功能文档（markdown），评测基准来自该文档 | 通常在 app 仓库内，如 `task42\feature.md`；条目越原子化评测越细 |
| **被测 app 仓库** | 可构建的 HarmonyOS 工程根目录（含 `AppScope/module.json5`、entry 模块） | 注意是**目录**而非单个文件；仓库现状即被测实现，流水线不修改它 |
| **输出目录** | 全部产物的落盘位置 | 建议统一为 `results\<app名>_spec_eval`，每个 app 独立目录，互不干扰 |
| **设备** | hdc 目标：模拟器 `127.0.0.1:555x` 或真机序列号 | **设备标识因机器而异，通常整行省略**，流水线在预检阶段自动探测在线设备（含模拟器/真机自动决策）；仅当多台设备同时在线需要二选一时才显式填写。真机需要签名材料 |

### 方式二：脚本一键启动

```powershell
python scripts\start.py `
    --spec   myapp\feature.md `
    --repo   myapp `
    --out-dir results\myapp_spec_eval
```

脚本先执行环境自检（DevEco/hdc/ohpm/Python），随后完成 init，最后输出
agent 启动指令，原样发给 agent 即可，效果与方式一等价。
示例中的路径为相对路径（基于执行命令时的工作目录），也可换用绝对路径。

### 方式三：断点续跑

评测被中断（或 agent 意外退出）后，重新发送方式一的提示词即可：流水线
读取 `logs/*.done` 标记，**自第一个未完成步骤继续**，已完成步骤不重复执行。

### 进度查询

```powershell
python scripts\run_pipeline.py status --out-dir results\myapp_spec_eval
```

## 评测报告解读

- **通过率 = 通过 ÷ 全部已执行用例**（spec 场景用例与 EXTRA 用例均计入分母；"人工测试清单"中的条目未执行，不计入分母）
- **结果只有三种**：通过 / 失败 / MANUAL——所有未满足 spec 断言的已执行用例统一记为失败，不得用 `expectedFailure`、`skip` 或等效机制改变统计口径。MANUAL 表示无法自动化测试的条目（横竖屏/折叠屏、GPS/相机/传感器、纯主观动效、系统授权链路等），不生成用例、不进回归，单独汇总为"人工测试清单"留待人工验证，且不参与通过率分母
- **每条失败均包含五要素**：预期行为（spec 依据）、实际行为（页面实际呈现）、证据（dump 文件 + 复现步骤）、失败原因判定（app 缺陷 EX-xx / 用例侧 / 环境）、修复建议
- 报告由脚本从 md 自动生成 HTML，并内置结构自检闸（必需小节/括号配平/占位符残留）；md 按 `scripts/report_template.md` 模板填写生成

### 报告示例截选（摘自某真实 task 的 eval_report.md）

```markdown
## 结论

- 用例 14 条（1 Scenario = 1 method），**12 通过，2 失败**（失败原因见下文"失败用例分析"）
- 通过率：**12/14 = 85.7%**（口径：通过 ÷ 全部已执行用例，spec 场景与 EXTRA 用例均计入，MANUAL 未执行不计入分母）
- spec 覆盖：14/14（f1-f14 全映射，无 MANUAL）
- 2 条失败均为 app 功能缺失：EX-01（长按删除无响应）、EX-02（无完成标记控件）

## 用例结果总表

| ID | feature | 结果 | 说明 |
|---|---|---|---|
| s02 | 开始倒计时 | PASS | 开始 2.6s 后递减；状态行「专注中…」 |
| s07 | 删除任务 | **失败** | 长按真实列表项无删除响应（EX-01） |

## 失败用例分析

| 用例 | 预期行为 | 实际行为 | 证据 | 失败原因判定 |
|---|---|---|---|---|
| s07 删除任务 | 长按任务项后应出现删除入口，任务从列表消失 | 长按后页面无任何变化，任务仍完整显示；同元素单击可正常触发"选为当前任务"（对照证据） | 长按前后全页 dump 逐节点无差异；两个不同任务实例复现一致 | **app 缺陷（EX-01）**：长按删除未实现；用例侧无问题（有单击对照证据） |
```
