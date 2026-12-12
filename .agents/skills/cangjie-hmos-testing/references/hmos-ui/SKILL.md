---
name: "cangjie-hmos-testing-ui"
description: "Cangjie ArkUI UI unit-test authoring and execution. Use when writing or running ohosTest UI unit tests for ArkUI pages or components: rendering, state, events, interaction, UI assertions, view injection, inspector checks, aa test or xdevice execution. Inputs: component source, target behavior, test files or project. Pair .cj writes with cangjie-lang-features and cangjie-std. Not for whole-app spec evaluation (hmos-app), non-UI unit tests (cangjie-std), runtime diagnosis (cangjie-hmos-app-diagnose)."
---

# 仓颉 ArkUI UI 单元测试

为 ArkUI 页面/组件编写并执行单元级 UI 测试：组件渲染、状态变化、事件回调、交互行为与渲染属性断言。
知识基线：HarmonyOS Test Kit（Beta，API 22）；以下契约以 XTS 工程实测为准（含官方文档与实测不一致处的勘误）。

证据优先级：当前 SDK 最小可复现实验 > 本文件实测契约 > docs_cangjie 官方文档 > 模型记忆。

## 边界

- spec-first 的整应用设备评测（构建已有 app → 真机回归 → 评测报告）：走父路由 `hmos-app`。
- 不依赖 UI 的纯逻辑单测：`cangjie-std`（可放本测试工程 `src/test/cangjie` 本地层直跑）。
- 组件编码规则与状态宏防错：`cangjie-hmos-arkui`；Hvigor/ohpm/签名构建失败：`cangjie-hmos-build`；
  运行期崩溃/hilog/截图诊断：`cangjie-hmos-app-diagnose`。
- 任何 `.cj` 写入前必须配对加载 `cangjie-lang-features` 与 `cangjie-std`。

## 能力分层与选层

1. **本地层**（无 UI 依赖的逻辑）：测试工程 `src/test/cangjie/`，std.unittest 直跑
   `cjpm test`，无需设备，反馈最快。计算/解析/状态机等放这里。
2. **UI 层**（渲染、状态、事件、交互）：`src/ohosTest/cangjie/` 测试包（dynamic 动态库），
   std.unittest 底座 + `ohos.ui_test` 控件驱动，必须真机/模拟器执行。
   本文件其余内容针对 UI 层。

三层模型：`std.unittest`（@Test/@TestCase/断言/Configuration/XmlReporter）是底座；
`TestRunner` + `AbilityDelegator`（kit.TestKit）做平台适配与调度；`ohos.ui_test`
（Driver/On/Component/UiWindow）提供控件查找与模拟操作，其脚本运行基础仍是单元测试框架。

## 测试工程结构（XTS 实测基线）

```text
test/entry/src/
├── main/cangjie/                            # 被测应用（主包，如 ohos_app_cangjie_entry）
│   ├── ability_stage.cj / main_ability.cj   # UIAbility：windowStage.loadContent("EntryView")
│   ├── index.cj                             # 宿主页 EntryView + 注入全局量（唯一 @Entry，无页面路由）
│   └── <组件>_<场景>_<序号>/                 # 被测视图目录，一个用例维度一个文件
│       └── View_<组件>_<属性组合>.cj
├── ohosTest/cangjie/                        # 测试包（output-type = dynamic，path 依赖主包）
│   ├── cjpm.toml
│   ├── list_test.cj                         # 测试套注册表（漏注册 = 永不执行且不报错）
│   ├── utility.cj                           # TestDriver/Screen/事件等待/JSON 工具库
│   ├── unittest_support/unittest_engine.cj  # 自研 OpenHarmonyTestRunner
│   └── <组件>_<类别>_<属性>_<序号>_test.cj   # 测试套文件（@Test class）
└── test/cangjie/                            # 本地纯逻辑单测（std.unittest 直跑）
    └── example_test.cj
```

测试包 `cjpm.toml` 关键项（缺一不可）：

```toml
[package]
  cjc-version = "1.1.0"
  compile-option = "--dy-std --cfg=\"${COMPILE_CONDITION_ENTRY}\""
  link-option = "--unresolved-symbols=ignore-all"
  name = "ohos_app_cangjie_entry_test"
  output-type = "dynamic"            # 测试包以动态库打进测试 hap
[dependencies]
  [dependencies.ohos_app_cangjie_entry]
    path = "../../../"               # path 依赖指向主包
# targets 含 aarch64-linux-ohos / x86_64-linux-ohos（DEVECO_CANGJIE_HOME / DEVECO_OH_NATIVE_HOME 链接配置）
# 覆盖率开关：--cfg coverage=true/false（runner 据此执行 __gcov_dump 并输出 GENERATE_COVERAGE 路径）
```

## 宿主页注入模式（核心机制）

应用不做页面路由；宿主页把三个 `@State` 列表经 `aboutToAppear` 暴露为模块级全局量，
测试包跨包写入实现"动态换被测视图 + 回读确认"：

```cangjie
// index.cj（主包）
public var modtestSuiteText: ObservedArrayList<String> = ObservedArrayList<String>([""])
public var modtestCaseText: ObservedArrayList<String> = ObservedArrayList<String>([""])
public var modtestView: ObservedArrayList<(CustomView) -> CustomView> =
    ObservedArrayList<(CustomView) -> CustomView>([{_ => cjtest(Option<CustomView>.None)}])

@Entry
@Component
class EntryView {
    @State var testSuiteText: ObservedArrayList<String> = ObservedArrayList<String>([""])
    @State var testCaseText: ObservedArrayList<String> = ObservedArrayList<String>([""])
    @State var testView: ObservedArrayList<(CustomView) -> CustomView> = /* 同 modtestView 初始值 */
    @State var TestFlag = true

    func aboutToAppear() {          // 页面状态暴露为全局，测试包可注入
        modtestSuiteText = this.testSuiteText
        modtestCaseText = this.testCaseText
        modtestView = this.testView
    }

    func build() {
        Column {
            TextArea(text: testSuiteText[0]).id("testSuiteText").onChange({ _:String => TestFlag = false })
            TextArea(text: testCaseText[0]).id("testSuiteCase").onChange({ _:String => TestFlag = false })
            Button('TestButton').id('testButton').onClick({ _:TouchEvent => TestFlag = true })
            if (TestFlag) { Column { testView[0]() } }   // 被测视图插槽
        }
    }
}
```

被测视图（主包，不打 @Entry）——被测控件统一 `id("Button_comattr_id")`：

```cangjie
@Component
public class View_Button_comattr_align_dire_1 {
    func build() {
        Row(space: 5i64.vp, child: { =>
            Button({ => Text("sidebar content1").fontSize(20i64.vp) })
                .id("Button_comattr_id")
                .align(Alignment.TopStart).direction(Direction.Ltr)
        }).width(100i64.percent)
    }
}
```

## 用例模板（原样可抄）

```cangjie
package ohos_app_cangjie_entry_test
import std.unittest.*
import std.unittest.common.*
import std.unittest.testmacro.*
import ohos.base.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.ui_test.*
import ohos_app_cangjie_entry.modtestSuiteText
import ohos_app_cangjie_entry.modtestCaseText
import ohos_app_cangjie_entry.modtestView
import ohos.arkui.component.custom_component.CustomView
import ohos_app_cangjie_entry.Button_ca_align_direction_01.*

@Test
class Button_comattr_align_dire_1_test {
    /*
     * @tc.number : TestButton_comattr_align_dire_0100
     * @tc.name   : TestCase_1
     * @tc.desc   : test the comattr of the Button
     * @tc.size   : MediumTest
     * @tc.type   : Function
     * @tc.level  : Level 0
     */
    @TestCase
    @Tag[APILevel22, TestLevel0]
    func TestCase_1(): Unit {
        Hilog.info(0u32, "CangjieTest", "testcase TestCase_1 begins.")
        // ① 等宿主页就绪（固定信号：testButton 在场）
        TestDriver.driver.waitForComponent(On().id("testButton"), 3000i32)
        // ② 注入被测视图 + 套名/用例名（launch 为 SDK 提供、未公开文档，语义为派发注入块执行）
        launch{
            modtestView[0] = {_:CustomView => View_Button_comattr_align_dire_1(Option<CustomView>.None)}
            modtestSuiteText[0] = "Button_comattr_align_dire_1_test"
            modtestCaseText[0] = "TestCase_1"
        }
        // ③ 回读宿主页 TextArea 文本，确认注入已生效（状态驱动的同步）
        TestDriver.driver.waitForComponent(On().text("Button_comattr_align_dire_1_test"), 3000i32)
        TestDriver.driver.waitForComponent(On().text("TestCase_1"), 3000i32)
        // ④ 点击 testButton 触发插槽渲染，等被测控件出现
        TestDriver.driver.waitForComponent(On().id("testButton"), 1000i32).getOrThrow().click()
        TestDriver.driver.waitForComponent(On().id("Button_comattr_id"), 3000i32)
        // ⑤ inspector 属性断言：期望值是 JSON 序列化字符串（带转义引号）
        @Expect(Screen.getTheOnlyUiComponentWhoseIdEqualsTo("Button_comattr_id")["align"], "\"Alignment.TopStart\"")
        @Expect(Screen.getTheOnlyUiComponentWhoseIdEqualsTo("Button_comattr_id")["direction"], "\"Direction.Ltr\"")
        Hilog.info(0u32, "CangjieTest", "testcase TestCase_1 ends.")
    }
}
```

参数矩阵（如 `Alignment` 9 值 × `Direction` 3 值）显式展开为 `TestCase_1..N`，不做参数化循环；
对应视图文件一一对应（`View_..._1.cj` 到 `View_..._N.cj`）。

## 注册与执行链路

- 注册：`list_test.cj` 中 `registerTestSuite { Button_comattr_align_dire_1_test() }`；
  文件尾 `TestRunner.registerCreator("OpenHarmonyTestRunner") {...}` 对应命令行 runner 名。
- runner：`onPrepare` 把全部注册项实例化并 `asTestSuite()` 入 map；`onRun` 校验 `-m` 模块名
  （`BundleManager.getBundleInfoForSelf`）、启动 mainElement Ability，`spawn` 中按
  `-s class` 过滤执行：支持 `Class` 与 `Class#case`（后者经
  `Configuration.setByName("filter", "类名.用例名")` 实现用例粒度——官方文档"仅支持
  TestClass 粒度"已过时，以实测为准）。
- 报告：`XmlReporter` 落 `/data/storage/el1/base/tests/test-default.<套名>.xml`，runner
  读回按 20 行一段经 `delegator.print` 输出；`<error>` 被改写为 `<failure>`（保留首条
  非空信息），`<skipped>` 用例被剔除并修正计数。
- xdevice（XTS 提交场景）`Test.json` 要点：driver `OHCJUnitTest`，`bundle-name/module-name`，
  三级超时；kits：`AppInstallKit`（安装 hap）+ `ShellKit`（`power-shell wakeup`、
  `power-shell timeout -o 99999999` 防熄屏、`uinput -T -g 100 100 500 500` 触摸校准），
  teardown `bm uninstall -n <bundle>`。

开发者执行命令（设备预置之后）：

```shell
hdc shell param set persist.ace.testmode.enabled 1          # 开 ArkUI 测试模式（重启生效）
hdc shell param set persist.sys.suspend_manager_enabled 0   # 关后台应用冻结（重启生效）
hdc shell aa test -b <bundleName> -m <moduleName> -s unittest OpenHarmonyTestRunner -s class <套名>[,<套名2#用例名>]
```

## 编写纪律（硬约束）

1. **先注册后提交**：新测试套必须在 `list_test.cj` 注册；漏注册的文件永不执行且无任何报错。
2. **等待链代替裸 sleep**：每个 UI 断言前用 `waitForComponent(On().id/text(...), 3000)`
   确认目标在场；不用固定 sleep 顶替等待。
3. **稳定 id 契约**：被测控件用专用 id 定位；优先 id，不用坐标；text 只用于注入回读确认。
4. **inspector 期望是序列化字符串**：`@Expect(comp["align"], "\"Alignment.TopStart\"")`；
   期望值来自被测视图源码设置的属性，不从运行结果反推；不确定时先取实际值再写期望
   （`UiComponent.dump()` 可打印该 id 的全部 `$attrs`）。
5. **唯一性强制**：断言用 `Screen.getTheOnlyUiComponentWhoseIdEqualsTo/TextEqualsTo`
   （多命中抛 `AmbiguousUiComponentsFound`）；不用 `findComponents()[0]` 掩盖歧义。
6. **用例自包含**：每个 `@TestCase` 开头等待宿主页就绪并重新注入三个全局量；
   不依赖前一用例遗留的页面状态。
7. **一维度一文件、一组合一用例**：文件名 `<组件>_<类别>_<属性>_<序号>_test.cj`，
   配 `@tc.*` 注释元数据与 `@Tag[APILevel22, TestLevel0]`；不为凑覆盖率合并断言维度。
8. **UiTest 禁止并发**：用例内不开 spawn 调 UiTest，不做多进程并行执行（错误码 17000002）。
9. **失败可诊断**：关键步骤打 Hilog（用例开始/结束、进入的页面名）；断言失败信息带实测值。
10. **纯逻辑下沉本地层**：无 UI 依赖的逻辑放 `src/test/cangjie` 直跑；UI 层只测渲染/状态/交互。
11. **最小重跑**：修复后只重跑受影响的测试套或 `Class#case` 用例，不整包全量回归。

## 断言 API 速查（API 22）

- `On`（链式 AND）：`id(v)`、`text(v, pattern!)`、`onType(v)`、`description(v, pattern!)`、
  `clickable/checked/checkable/enabled/focused/scrollable/selected(b!: Bool = true)`、
  `isBefore(on)` / `isAfter(on)` 相对定位；`MatchPattern`：Equals/Contains/StartsWith/EndsWith。
- `Component`（`findComponent` 返回 `?Component`）：操作 `click() doubleClick() longClick()
  inputText(String) clearText() dragTo(target) pinchIn/Out(scale) scrollSearch(On)
  scrollToTop/Bottom(speed!)`；属性 `getBounds(): Rect getBoundsCenter(): Point getId()
  getText() getType() getDescription()`；状态 `isClickable() isChecked() isEnabled()
  isFocused() isScrollable() isSelected()`。
- `Driver`：`create()`、`findComponent(On): ?Component`、`findComponents(On): ?Array<Component>`、
  `waitForComponent(On, Int32): ?Component`、`assertComponentExist(On)`（失败抛 17000003）、
  `click/doubleClick/longClick(x, y)`、`swipe/drag/fling(...)`、`inputText(Point, String)`、
  `pressBack() pressHome()`、`wakeUpDisplay()`、`delayMs(Int32)`、`screenCap(String)`、
  `createUiEventObserver()`（`OnceType`：ToastShow/DialogShow，监听弹窗文本）、
  `findWindow(WindowFilter)`。
- `AbilityDelegator`（kit.TestKit）：`getAbilityDelegator() getArguments() startAbility(Want)
  getCurrentTopAbility() print(String) finishTest(String, Int64) executeShellCommand(cmd, timeoutSecs!)`。
- **SDK 框架库提供、公开文档未收录**（工程实测可用）：`launch { ... }`（注入块派发）、
  `getInspectorByKey(id): String`（组件 inspector JSON，工程内经 `UiComponent["属性名"]`
  封装为 `$attrs` 取值）。SDK 升级时先做最小编译实验核实这两个符号。
- 事件等待（utility.cj 基建）：`logEvent/waitForEventWithName`（Mutex + Timer + Monitor），
  用于等待异步 UI 事件（如 `@Watch` 回调落地后的状态断言），替代轮询 sleep。

## 常见故障速查

| 现象 | 原因 | 处理 |
|---|---|---|
| `Get windows failed/GetRootByWindow failed` | 设备 ArkUI 测试模式未开 | `param set persist.ace.testmode.enabled 1` + 重启；同时关闭后台冻结 |
| `17000002 does not support concurrent calls` | UiTest 接口被并发调用 | 用例内串行调用；不并行跑多进程 |
| `does not exist on current UI! ...` | 取到控件后界面又变化 | 操作后重新 `waitForComponent` 定位，不跨界面复用 Component 对象 |
| 用例"没跑" | `list_test.cj` 漏注册 / `-s class` 名不匹配 / package 不一致 | 核对注册表、类名、包名 |
| 断言值对不上 | inspector 属性是序列化字符串 | 期望值带转义引号；先 dump 实际值再校正 |
| UiTest 调用报错/接口不可用 | 进程非 `aa test` 拉起，或 APL 不足 | 只在 aa test 拉起的进程中调 UiTest；测试 hap APL ≥ normal |

## 完成门禁（自检清单）

1. 测试包构建通过（`hvigorw assembleHap` 或 DevEco）；ohosTest 的 path 依赖与 targets 配置完整。
2. 新测试套已注册 `list_test.cj`；类名、文件名、package（`ohos_app_cangjie_entry_test`）一致。
3. 被测视图 id 与用例定位器一致；注入的三个全局量名与宿主页导出一致。
4. 设备预置完成（testmode / 后台冻结关闭）；`aa test` 单套执行，XML `failures="0"`。
5. 参数矩阵与视图文件一一对应（`TestCase_N` ↔ `View_..._N`），`@tc.*` 与 `@Tag` 齐全。
6. 修复后仅重跑受影响套；结论引用 XML 实测数字，不引用记忆中的历史结果。
