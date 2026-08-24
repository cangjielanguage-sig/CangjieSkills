---
name: deveco-cli-enhance
description: "Optional nested DevEco CLI enhancements for cangjie-hmos-app-diagnose. Use only after the parent diagnosis Skill is loaded and an existing devecocli command is available; add device, emulator, run --skip-build, UI, and log capabilities at the parent's numbered hooks. Not for standalone diagnosis, CLI setup, or Cangjie builds."
---

# DevEco CLI 诊断增强子 Skill

## 与父 Skill 的契约

本 Skill 是 `cangjie-hmos-app-diagnose` 的可选子 Skill，不可独立替代诊断流程。

1. 仅当父 Skill 已加载，且父 Skill 的一次性探测确认 `devecocli` 可用时读取本 Skill。
2. 先用 `devecocli --help`、`devecocli <command> --help` 和叶子命令 `--help` 确认当前安装版本的真实参数，再在父 Skill 的对应挂接点调用。
3. CLI 有即用、无即不用。某个叶子能力首次调用失败、命令缺失或输出不满足任务时，本轮停止该能力，不改参数反复重试，立刻返回父 Skill 当前步骤。互不依赖的其它能力仍可按需尝试一次。
4. 不安装、不升级、不修复 CLI，也不触发 setup Skill。用户明确要求改变 CLI 环境时，退出本 Skill 并返回父 Skill，由父 Skill 加载同目录 `deveco-cli-setup/SKILL.md`。
5. 禁止调用 `devecocli build`。`run` 只允许在 `cangjie-hmos-build/build.py` 已构建成功、HAP 存在且 ABI 匹配时使用 `--skip-build`。
6. 本 Skill 只补充命令结果和原子操作。截图与控件树基线、交互场景、等待、断言、diff、hilog 全量归档、交叉分析和最终报告始终由父 Skill 完成。

## 一次性帮助确认

只读取当前任务需要的命令面，避免无关探测：

```powershell
devecocli --help
devecocli device --help
devecocli emulator --help
devecocli run --help
devecocli ui --help
devecocli log --help
```

无需同时执行所有命令。进入某个挂接点后，再读取需要的叶子命令 `--help`。帮助中没有目标命令或参数时，直接跳过该能力。

## 挂接点 1：设备与模拟器

父步骤 `hdc list targets` 完成后，只在需要结构化选择设备、管理既有模拟器或注入诊断场景时使用本挂接点。

### 1.1 结构化设备选择

```powershell
devecocli device list --help
devecocli device list --format json
devecocli device view --help
devecocli device view -t <name|serial> --format json
```

| 命令 | 适用时机 | 相比父流程的增强 |
|------|----------|------------------|
| `device list --format json` | 多设备、需要区分真机/模拟器或按名称选目标 | 返回名称、序列号、设备类型等结构化信息，减少只凭 HDC 序列号猜测 |
| `device view -t ... --format json` | 需要确认单设备系统版本或详情 | `-t` 可接受名称或序列号，提供后续命令的统一目标 |

若 CLI 设备结果与 `hdc list targets` 冲突，以 HDC 可连接性为准，并把 CLI 结果仅作为补充事实。

### 1.2 既有模拟器管理

```powershell
devecocli emulator list --help
devecocli emulator list --format json
devecocli emulator start --help
devecocli emulator start "<name>"
devecocli emulator stop --help
devecocli emulator stop "<name|serial>"
devecocli emulator image list --help
devecocli emulator image list --all --format json
```

- `emulator list` 可查看未运行实例、运行状态、名称、序列号、设备类型和系统版本，补足 HDC 只能看见已连接目标的缺口。
- `device list` 基于 HDC 已连接目标，`emulator list` 基于当前进程身份可见的本地 Emulator 实例目录，两者结果可能不同。`emulator list` 为空只表示当前执行上下文未发现本地实例；若 HDC 已连接模拟器，仍可按序列号继续设备、运行、UI 和日志诊断，不要为补齐列表修改用户的 Emulator 配置。
- 当 HDC 为空但已有 stopped 实例时，可用 `emulator start` 启动用户选定的现有实例。若本任务启动了实例，任务结束时可用 `emulator stop` 恢复原状态。
- `emulator image list --all` 只用于确认镜像和下载状态，不自动下载。
- 镜像下载/删除、实例创建/删除、许可接受会改变环境。只有用户明确要求并授权后，才分别读取 `emulator image download/remove --help`、`emulator create/delete --help`、`emulator license --help` 并执行。

### 1.3 模拟器诊断场景

仅对运行中的模拟器使用。DevEco CLI 在调用下列场景控制命令前会检查宿主机 `Emulator.exe -version`，要求版本不低于 7.0.0；这不是 HarmonyOS 镜像、API 或设备软件版本要求，也不限制 `emulator list/start/stop`。版本不满足或某项命令首次失败时，跳过该项。

| 诊断需要 | 可选命令 | 作用 |
|----------|----------|------|
| 摇一摇 | `devecocli emulator shake --target <name|serial>` | 触发一次摇动事件 |
| 电源状态 | `devecocli emulator power --target <name|serial>` | 模拟一次电源键，检查前后台或亮灭屏行为 |
| 屏幕旋转 | `devecocli emulator rotate <left|right> --target <name|serial>` | 检查横竖屏布局 |
| 音量键 | `devecocli emulator volume <up|down> --target <name|serial>` | 模拟音量增减 |
| 折叠形态 | `devecocli emulator fold <state> --target <name|serial>` | 按叶子帮助选择当前折叠机型支持的状态 |
| 电量/充电 | `devecocli emulator battery --target <target> --level <0-100>` 或 `--status <charging|discharging>` | 每次只设置电量或充电状态之一 |
| 位置/方向 | `devecocli emulator geolocation --target <target> --longitude <value>`，或改用 `--latitude`、`--altitude`、`--direction` | 每次只注入一个定位维度 |
| 连续运动 | `devecocli emulator scene <outdoorRunning|outdoorCycling|drivingNavigation> --target <target>` | 复现跑步、骑行或导航场景 |
| 传感器 | `devecocli emulator sensor --target <target> --light-intensity <value>`，或改用 `--humidity`、`--temperature`、`--steps`、`--heartrate` | 每次只注入一个传感器值 |

每次场景注入前读取对应叶子 `--help`，记录注入前状态；可能持续生效的场景在诊断结束后按帮助恢复或停止。

## 挂接点 2A：运行既有构建产物

仅在以下条件全部满足时调用：

- `cangjie-hmos-build/build.py` 已输出 `BUILD SUCCESSFUL`；
- 待运行 `.hap` 已存在；
- 产物 ABI 与目标设备匹配；
- `devecocli run --help` 明确包含 `--skip-build`。

```powershell
devecocli run --help
devecocli run --skip-build --module <module> --device <name|serial> --ability <ability>
```

按当前帮助补充 `--product`、`--module`、`--device` 和 `--ability`。不得使用不带 `--skip-build` 的 `run`，也不得使用 `--apply`、`--hotreload` 或 `--hotreload-apply`，因为这些路径可能进入 CLI 构建链。

验证不能只看退出码，必须同时确认：

1. 安装阶段没有失败；
2. Ability 启动成功；
3. 目标应用窗口已在前台。

三项都成功后，回到父步骤 2，并可给 `ui_capture.py` 传 `--no-launch`，避免重复安装/启动。任一项失败就停止 CLI run，本轮不重试，父步骤继续使用原有 `--hap` 流程。

`--uninstall` 会清除旧安装及应用数据，只有用户明确要求时使用。

## 挂接点 2B：窗口、节点与指定显示屏取证

父步骤 2 的原始截图和控件树仍是基线。需要确认前台/多窗口、查询单节点、限制树深度或指定显示屏时，可补充：

```powershell
devecocli ui window list --help
devecocli ui window list --device <name|serial> --format json
devecocli ui layout --help
devecocli ui layout --device <name|serial> --format json --mode simplified
devecocli ui screenshot --help
devecocli ui screenshot --device <name|serial> --path <directory-or-png>
```

| 命令 | 增强点 |
|------|--------|
| `ui window list` | 返回窗口 ID、名称、进程 ID、显示 ID 和焦点状态；`--all` 可包含系统窗口 |
| `ui layout` | 按当前帮助使用 `--window`、`--all-windows`、`--id`、`--depth` 或 `full/simplified` JSON，减少无关树节点 |
| `ui screenshot` | 用 `--display` 选择显示屏，并将截图直接保存到目录或 PNG 路径 |

先用窗口列表确认目标应用在前台，再读取节点或执行操作。节点有 ID 时优先用 ID；没有 ID 时从 `bounds` 计算中心坐标。若结果是桌面而非目标应用，停止 CLI UI 能力并回到父 Skill“常见问题排查”。

## 挂接点 3：UI 单步探针

仅在编写父步骤 3 的完整场景前，快速确认单个节点、坐标或交互是否有效时使用。每次先读取对应叶子命令 `--help`。

| 原子动作 | 可选命令 |
|----------|----------|
| 单击 | `devecocli ui click --device <target> --id <id>`，或传 `<x> <y>` |
| 双击 | `devecocli ui doubleclick --device <target> --id <id>`，或传 `<x> <y>` |
| 长按 | `devecocli ui longclick --device <target> --id <id>`，或传 `<x> <y>` |
| 滑动 | `devecocli ui swipe --device <target> <x1> <y1> <x2> <y2>`，可按帮助使用 `--speed` |
| 甩动 | `devecocli ui fling --device <target> <x1> <y1> <x2> <y2>`，可按帮助使用 `--speed` |
| 拖动 | `devecocli ui drag --device <target> <x1> <y1> <x2> <y2>`，可按帮助使用 `--speed` |
| 方向甩动 | `devecocli ui dircfling <up|down|left|right> --device <target>` |
| 输入文本 | `devecocli ui text <text> --device <target> --id <id>`，或按帮助使用坐标/当前焦点 |

CLI 原子操作不提供父流程的 `back`、`home`、`wait`、`snapshot`、断言、diff 和报告。探针成功后仍回到父步骤生成并执行完整场景；探针失败则停止该原子能力，直接使用父流程动作。

## 挂接点 4：应用级、时间窗与崩溃日志

父步骤 4 已清空日志并启动/复现问题后，需要快速缩小范围或读取 Faultlogger 崩溃文件时使用：

```powershell
devecocli log --help
devecocli log --device <name|serial> --bundle-name <bundle> --level E --from 5m --tail 200
devecocli log --device <name|serial> --crash --bundle-name <bundle>
```

| 选项 | 增强点 |
|------|--------|
| `--bundle-name` | 自动解析运行中应用 PID，聚焦应用进程 |
| `--from` / `--to` | 用 `30s`、`5m` 等相对时间窗截取日志 |
| `--tail` | 只返回最后 N 行，减少上下文噪声 |
| `--follow` | 复现期间实时跟随；不能与 `--to` 同用 |
| `--crash` | 从 Faultlogger 输出该 bundle 的最新崩溃日志 |
| `--keyword` | 向 hilog 传递关键字过滤 |

CLI 日志只用于快速聚焦。`hilog -r`、全量日志、错误日志文件和重复复现证据仍由父步骤完成。若 CLI 过滤为空而 HDC 原始日志有内容，停止该能力并使用父流程的 `Select-String` 或 tag 过滤。

## 返回父 Skill

每个挂接点结束后只向父 Skill返回：

- 实际执行的命令及当前帮助确认过的参数；
- 成功得到的结构化事实或原子操作结果；
- 首次失败后已停用的能力及失败原因；
- 父流程下一步应继续使用的既有输入或产物。

不得在子 Skill 内直接输出最终诊断报告。
