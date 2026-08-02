# 仓颉 DFX 场景索引

先选择 DFX 方向，再通过该方向下的问题族索引缩小范围，最后按可观察症状进入具体场景。问题跨越多个分类时，先解决阻塞后续诊断的问题，例如先恢复编译，再建立性能基线。

方向索引：[编译修复](#1-编译修复)｜[性能优化](#2-性能优化)｜[运行时异常](#3-运行时异常)｜[内存优化](#4-内存优化)

## 1. 编译修复

### 1.1 问题族索引

| 问题族 | 适用范围 | 详细说明 |
|---|---|---|
| 类型转换与 Option | 解析、转型、泛型约束与型变 | [进入](../compile_errors/README.md#1-类型转换与-option) |
| 包、导入与可见性 | package 路径、符号冲突、访问级别 | [进入](../compile_errors/README.md#2-包导入与可见性) |
| 宏包与展开 | 宏包边界、展开阶段、宏依赖配置 | [进入](../compile_errors/README.md#3-宏包与展开) |
| CFFI、链接与目标架构 | foreign 声明、链接符号、ABI 与装载 | [进入](../compile_errors/README.md#4-cffi链接与目标架构) |
| 语法、声明与表达式 | 关键字、初始化、Bool 条件与表达式类型 | [进入](../compile_errors/README.md#5-语法声明与表达式) |
| 函数、Lambda 与重载 | 参数、返回类型、函数值、闭包逃逸 | [进入](../compile_errors/README.md#6-函数lambda-与重载) |
| class、struct 与 interface | 值语义、接口契约、继承和构造链 | [进入](../compile_errors/README.md#7-classstruct-与-interface) |
| match 与模式匹配 | 穷举、分支类型、守卫与绑定作用域 | [进入](../compile_errors/README.md#8-match-与模式匹配) |
| cjpm 配置、依赖与构建上下文 | 项目配置、依赖解析、Profile 和子命令 | [进入](../compile_errors/README.md#9-cjpm-配置依赖与构建上下文) |
| 诊断升级与编译器问题 | 级联诊断、编译器崩溃、SDK 版本回归 | [进入](../compile_errors/README.md#10-诊断升级与编译器问题) |

### 1.2 具体场景索引

| 可观察症状 | 场景 | 详细说明 |
|---|---|---|
| String 不能赋给整数、解析失败被静默替换 | 类型转换与 Option：字符串转数值 | [查看](../compile_errors/README.md#11-字符串转数值与失败语义) |
| `as` 结果被当成目标类型直接使用 | 类型转换与 Option：安全向下转型 | [查看](../compile_errors/README.md#12-安全向下转型与-option) |
| 泛型容器或接口实参看似兼容却不能赋值 | 类型转换与 Option：泛型约束与不型变 | [查看](../compile_errors/README.md#13-泛型约束与不型变) |
| package 声明与 src 下路径不同 | 包、导入与可见性：包路径不一致 | [查看](../compile_errors/README.md#21-包声明与目录路径不一致) |
| 同名声明冲突、导入后仍找错符号 | 包、导入与可见性：导入冲突 | [查看](../compile_errors/README.md#22-导入冲突与重命名) |
| public API 暴露 internal/private 类型 | 包、导入与可见性：访问级别泄漏 | [查看](../compile_errors/README.md#23-访问级别与重新导出) |
| 宏定义与调用放在同一普通包 | 宏包与展开：宏包边界 | [查看](../compile_errors/README.md#31-宏包与调用包边界) |
| 只看到展开后的语义错误，误改宏调用方 | 宏包与展开：阶段诊断 | [查看](../compile_errors/README.md#32-宏展开阶段与普通语义阶段) |
| `cjpm.toml` 宏依赖或 compile-option 错误 | 宏包与展开：构建配置 | [查看](../compile_errors/README.md#33-宏依赖与构建配置) |
| foreign 声明的类型、inout 或 unsafe 不匹配 | CFFI、链接与目标架构：声明映射 | [查看](../compile_errors/README.md#41-cffi-类型映射与-unsafe-边界) |
| undefined symbol、库搜索路径或链接顺序错误 | CFFI、链接与目标架构：链接符号 | [查看](../compile_errors/README.md#42-链接符号与库搜索路径) |
| 库能找到但架构、ABI 或运行时装载失败 | CFFI、链接与目标架构：目标平台 | [查看](../compile_errors/README.md#43-目标架构abi-与动态库装载) |
| 关键字被当作标识符、类型定义放进函数或源码结构错误 | 语法、声明与表达式：源码结构 | [查看](../compile_errors/README.md#51-关键字声明位置与源码结构) |
| `let` 或参数被重复赋值、局部变量读取前未初始化 | 语法、声明与表达式：变量与初始化 | [查看](../compile_errors/README.md#52-letvarconst-与初始化状态) |
| `if`/`while` 使用非 Bool，或无 `else` 的 `if` 被当作值 | 语法、声明与表达式：条件与表达式 | [查看](../compile_errors/README.md#53-bool-条件与复合表达式类型) |
| 命名参数、默认参数的声明或调用形式错误 | 函数、Lambda 与重载：参数调用 | [查看](../compile_errors/README.md#61-位置参数命名参数与默认值) |
| 函数或 Lambda 返回 Unit，或函数签名与上下文不匹配 | 函数、Lambda 与重载：返回与函数类型 | [查看](../compile_errors/README.md#62-返回类型函数类型与-lambda-推断) |
| 重载函数值无唯一类型、捕获局部 var 的闭包逃逸 | 函数、Lambda 与重载：重载与闭包 | [查看](../compile_errors/README.md#63-重载歧义与闭包逃逸) |
| struct 普通函数修改字段，或 `let` 值调用 `mut` 函数 | class、struct 与 interface：struct 可变性 | [查看](../compile_errors/README.md#71-struct-值语义与-mut-修改) |
| 接口或抽象成员缺失，public、mut 或签名不匹配 | class、struct 与 interface：实现契约 | [查看](../compile_errors/README.md#72-接口与抽象成员实现契约) |
| 继承、override、redef 或 `super` 构造链错误 | class、struct 与 interface：继承与构造 | [查看](../compile_errors/README.md#73-继承overrideredef-与构造链) |
| `match` 不穷举，或通配符使后续分支不可达 | match 与模式匹配：穷举 | [查看](../compile_errors/README.md#81-match-穷举与不可达分支) |
| `match`/`if` 分支最终类型包含 Unit 或彼此不一致 | match 与模式匹配：分支类型 | [查看](../compile_errors/README.md#82-matchif-分支类型与-unit) |
| `where`、`&&`、可反驳模式或绑定作用域使用错误 | match 与模式匹配：模式与作用域 | [查看](../compile_errors/README.md#83-模式守卫可反驳模式与绑定作用域) |
| `[package]`/`[workspace]` 冲突、必填字段或版本不合法 | cjpm 配置、依赖与构建上下文：项目配置 | [查看](../compile_errors/README.md#91-packageworkspace-与版本字段) |
| 依赖路径、循环依赖、Git 引用或锁文件解析失败 | cjpm 配置、依赖与构建上下文：依赖解析 | [查看](../compile_errors/README.md#92-依赖路径循环依赖与锁文件) |
| 单文件能编译但 cjpm、Profile 或特定子命令失败 | cjpm 配置、依赖与构建上下文：构建上下文 | [查看](../compile_errors/README.md#93-单文件与项目构建profile-和子命令参数) |
| 一处根因产生大量后续错误，修复后多数诊断消失 | 诊断升级与编译器问题：级联诊断 | [查看](../compile_errors/README.md#101-首个根因与级联诊断) |
| cjc 崩溃、内部错误或收到信号 | 诊断升级与编译器问题：编译器崩溃 | [查看](../compile_errors/README.md#102-编译器崩溃内部错误与最小复现) |
| 相同源码在不同 SDK、target 或 Profile 上结果不同 | 诊断升级与编译器问题：版本回归 | [查看](../compile_errors/README.md#103-sdktarget-与版本回归) |

---

## 2. 性能优化

### 2.1 问题族索引

| 问题族 | 适用范围 | 详细说明 |
|---|---|---|
| 算法复杂度与重复工作 | 嵌套扫描、不变结果、提前停止 | [进入](../performance/README.md#2-算法复杂度与重复工作) |
| 集合与访问模式 | 成员查询、容量、顺序与去重 | [进入](../performance/README.md#3-集合与访问模式) |
| 字符串与 Unicode | 循环拼接、Rune 转换、惰性分割 | [进入](../performance/README.md#4-字符串与-unicode) |
| 分配、复制与对象生命周期 | 中间集合、复制、缓冲高水位 | [进入](../performance/README.md#5-分配复制与对象生命周期) |
| 函数、Lambda 与热路径抽象 | Lambda 创建、闭包捕获、异常热路径 | [进入](../performance/README.md#6-函数lambda-与热路径抽象) |
| 缓存与预计算 | 记忆化、失效语义、容量上限 | [进入](../performance/README.md#7-缓存与预计算) |
| spawn、Future 与同步 | 任务粒度、等待位置、锁范围 | [进入](../performance/README.md#8-spawnfuture-与同步) |
| I/O、日志与批处理 | 循环输出、批量接口、基准边界 | [进入](../performance/README.md#9-io日志与批处理) |
| CFFI 与跨语言边界 | foreign 批量调用、CString、原始数组窗口 | [进入](../performance/README.md#10-cffi-与跨语言边界) |
| 类型与数据表示 | class/struct 选择、值复制、Any 类型检查 | [进入](../performance/README.md#11-类型与数据表示) |
| 背压与有界并发 | 在途窗口、超时与协作取消 | [进入](../performance/README.md#12-背压与有界并发) |

### 2.2 具体场景索引

| 可观察症状 | 场景 | 详细说明 |
|---|---|---|
| 嵌套扫描、输入扩大后耗时非线性增长 | 算法复杂度与重复工作：嵌套扫描 | [查看](../performance/README.md#21-嵌套扫描与输入规模) |
| 相同输入的稳定结果在循环中反复计算 | 算法复杂度与重复工作：不变计算 | [查看](../performance/README.md#22-不变结果的重复计算) |
| 只需存在性却统计或构造全部结果 | 算法复杂度与重复工作：提前停止 | [查看](../performance/README.md#23-全量扫描与可提前停止) |
| 热点循环反复 `contains` | 集合与访问模式：成员查询 | [查看](../performance/README.md#31-成员查询与集合选型) |
| 已知规模的集合构建中多次扩容 | 集合与访问模式：容量增长 | [查看](../performance/README.md#32-容量增长与预分配) |
| 去重后顺序变化或为保序反复扫描 | 集合与访问模式：顺序与去重 | [查看](../performance/README.md#33-顺序去重与哈希迭代) |
| 热点循环使用 `+` 反复生成 String | 字符串与 Unicode：循环拼接 | [查看](../performance/README.md#41-循环字符串拼接) |
| 同一文本反复转换 Rune 或字节数组 | 字符串与 Unicode：重复转换 | [查看](../performance/README.md#42-byterune-与重复转换) |
| 长字符串部分消费、固定数量分割或误把 lazySplit 当作流式解析 | 字符串与 Unicode：分割方式选择 | [查看](../performance/README.md#43-splitlazysplit-与提前消费) |
| 多轮处理创建只供下一步使用的中间集合 | 分配、复制与对象生命周期：循环融合 | [查看](../performance/README.md#51-中间集合与循环融合) |
| 循环中 clone、toArray 或复制缓冲 | 分配、复制与对象生命周期：所有权 | [查看](../performance/README.md#52-clonetoarray-与所有权) |
| 复用后容量长期保持峰值或旧数据串轮 | 分配、复制与对象生命周期：容量高水位 | [查看](../performance/README.md#53-缓冲复用与容量高水位) |
| 热点循环每轮创建同一 Lambda | 函数、Lambda 与热路径抽象：Lambda 创建 | [查看](../performance/README.md#61-循环内创建-lambda) |
| 长期回调捕获不需要的大型对象图 | 函数、Lambda 与热路径抽象：捕获范围 | [查看](../performance/README.md#62-闭包捕获与逃逸范围) |
| 正常未命中依赖异常完成控制流 | 函数、Lambda 与热路径抽象：异常热路径 | [查看](../performance/README.md#63-预期缺省值与异常热路径) |
| 同一请求重复执行相同纯计算 | 缓存与预计算：请求内记忆化 | [查看](../performance/README.md#71-请求内记忆化) |
| 配置变化后缓存仍返回旧结果 | 缓存与预计算：失效语义 | [查看](../performance/README.md#72-缓存失效与版本语义) |
| 便宜计算配合高基数一次性键，缓存查找和分配成本超过收益 | 缓存与预计算：缓存收益 | [查看](../performance/README.md#73-低命中缓存与计算成本) |
| 每个小元素都 spawn，调度成本超过工作量 | spawn、Future 与同步：任务粒度 | [查看](../performance/README.md#81-spawn-任务粒度) |
| spawn 后立即 get，代码实际仍串行 | spawn、Future 与同步：等待位置 | [查看](../performance/README.md#82-future-等待位置与并行退化) |
| 锁内包含昂贵计算或复合操作仍竞态 | spawn、Future 与同步：锁范围 | [查看](../performance/README.md#83-锁范围atomic-与复合操作) |
| 循环日志和格式化吞掉主要耗时 | I/O、日志与批处理：输出放大 | [查看](../performance/README.md#91-循环日志与输出放大) |
| 每条记录独立跨越 I/O 边界 | I/O、日志与批处理：批量接口 | [查看](../performance/README.md#92-逐项调用与批量接口) |
| benchmark 混入输入准备和输出 | I/O、日志与批处理：基准边界 | [查看](../performance/README.md#93-基准中的准备序列化与消费) |
| 循环为每个元素调用一次短 foreign 函数 | CFFI 与跨语言边界：逐元素调用 | [查看](../performance/README.md#101-逐元素-foreign-调用) |
| 同一 String 反复分配 CString | CFFI 与跨语言边界：CString 转换 | [查看](../performance/README.md#102-string-与-cstring-转换) |
| 数组跨 C 边界复制或 raw-data 窗口过长 | CFFI 与跨语言边界：原始数组窗口 | [查看](../performance/README.md#103-原始数组窗口与阻塞-c-调用) |
| 大量小型只读记录使用 class 且对象分配进入热点 | 类型与数据表示：小型不可变记录 | [查看](../performance/README.md#111-小型不可变记录与-class-分配) |
| 大型 struct 在传参与返回中频繁复制 | 类型与数据表示：值复制 | [查看](../performance/README.md#112-大型-struct-的值复制) |
| 同质热路径使用 Array&lt;Any&gt; 并逐项 `as` | 类型与数据表示：运行时类型检查 | [查看](../performance/README.md#113-any-容器与热路径类型检查) |
| 为全部输入一次性创建 Future，在途任务无上限 | 背压与有界并发：在途窗口 | [查看](../performance/README.md#121-无界在途任务) |
| 调用方超时后后台任务继续占用资源 | 背压与有界并发：协作取消 | [查看](../performance/README.md#122-超时取消与协作检查点) |

---

## 3. 运行时异常

### 3.1 问题族索引

| 问题族 | 适用范围 | 详细说明 |
|---|---|---|
| Option 与缺省值 | 缺省值解包、失败语义、可选链短路 | [进入](../runtime_exceptions/README.md#1-option-与缺省值) |
| 输入解析与参数契约 | 解析上下文、非法参数、非法状态 | [进入](../runtime_exceptions/README.md#2-输入解析与参数契约) |
| 数值、Range 与集合边界 | 算术策略、数组越界、并发修改 | [进入](../runtime_exceptions/README.md#3-数值range-与集合边界) |
| 异常层次与传播 | 宽泛捕获、异常转换、finally 掩盖 | [进入](../runtime_exceptions/README.md#4-异常层次与传播) |
| Future 与任务生命周期 | 任务异常、超时取消、主线程退出 | [进入](../runtime_exceptions/README.md#5-future-与任务生命周期) |
| 同步与并发状态 | Condition、死锁、共享状态 | [进入](../runtime_exceptions/README.md#6-同步与并发状态) |
| Resource、文件与流 | 自动关闭、短读、路径与所有权 | [进入](../runtime_exceptions/README.md#7-resource文件与流) |
| CFFI、unsafe 与原生故障 | 指针、原生所有权、ABI 与崩溃 | [进入](../runtime_exceptions/README.md#8-cffiunsafe-与原生故障) |
| Error、进程崩溃与平台边界 | 栈溢出、OOM、平台与退出状态 | [进入](../runtime_exceptions/README.md#9-error进程崩溃与平台边界) |

### 3.2 具体场景索引

| 可观察症状 | 场景 | 详细说明 |
|---|---|---|
| NoneValueException、无条件 `getOrThrow()` | Option 与缺省值：缺省值解包 | [查看](../runtime_exceptions/README.md#11-nonevalueexception-与业务缺省) |
| 缺失、空值、格式非法和越界被混为一类 | Option 与缺省值：失败语义 | [查看](../runtime_exceptions/README.md#12-缺失空值与解析失败) |
| 可选链中间为 None 后仍假定副作用发生 | Option 与缺省值：可选链 | [查看](../runtime_exceptions/README.md#13-可选链短路与副作用) |
| 解析失败后返回默认值且丢失字段上下文 | 输入解析与参数契约：解析上下文 | [查看](../runtime_exceptions/README.md#21-解析异常与错误上下文) |
| 负容量、非法超时或错误参数触发异常 | 输入解析与参数契约：非法参数 | [查看](../runtime_exceptions/README.md#22-illegalargument-与负容量) |
| 未启动、已关闭或错误调用顺序 | 输入解析与参数契约：非法状态 | [查看](../runtime_exceptions/README.md#23-illegalstate-与调用顺序) |
| 溢出、除零或算术策略不明确 | 数值、Range 与集合边界：算术策略 | [查看](../runtime_exceptions/README.md#31-溢出除零与算术策略) |
| Range 结束值导致数组 IndexOutOfBoundsException | 数值、Range 与集合边界：数组越界 | [查看](../runtime_exceptions/README.md#32-range-与数组越界) |
| 遍历集合时增删同一集合 | 数值、Range 与集合边界：并发修改 | [查看](../runtime_exceptions/README.md#33-迭代期间修改集合) |
| `catch (_)` 后返回默认值、根因消失 | 异常层次与传播：宽泛捕获 | [查看](../runtime_exceptions/README.md#41-宽泛捕获与默认值) |
| 包装异常后字段、操作和底层信息丢失 | 异常层次与传播：异常转换 | [查看](../runtime_exceptions/README.md#42-异常转换与上下文保留) |
| finally 再抛异常并覆盖业务根因 | 异常层次与传播：双故障 | [查看](../runtime_exceptions/README.md#43-finally-掩盖根因) |
| spawn 内异常直到 `Future.get()` 才出现 | Future 与任务生命周期：异常传播 | [查看](../runtime_exceptions/README.md#51-future-异常传播) |
| Future 超时后任务仍修改共享状态 | Future 与任务生命周期：超时取消 | [查看](../runtime_exceptions/README.md#52-超时不等于取消) |
| main 返回后后台输出和清理没有发生 | Future 与任务生命周期：主线程退出 | [查看](../runtime_exceptions/README.md#53-主线程退出与后台任务) |
| 未持锁创建 Condition、wait 或 unlock | 同步与并发状态：锁状态 | [查看](../runtime_exceptions/README.md#61-condition-与-mutex-状态) |
| 多个任务互相持锁等待且无异常 | 同步与并发状态：死锁 | [查看](../runtime_exceptions/README.md#62-死锁与锁顺序) |
| 并发计数丢失或复合操作竞态 | 同步与并发状态：共享状态 | [查看](../runtime_exceptions/README.md#63-共享状态与复合操作) |
| 异常或提前返回后文件、流未关闭 | Resource、文件与流：离开路径 | [查看](../runtime_exceptions/README.md#71-try-with-resources-与离开路径) |
| 忽略 read 返回长度并消费未填充缓冲 | Resource、文件与流：短读 EOF | [查看](../runtime_exceptions/README.md#72-eof短读与实际字节数) |
| 相对路径、权限或关闭所有权不清 | Resource、文件与流：路径所有权 | [查看](../runtime_exceptions/README.md#73-路径权限与关闭所有权) |
| 空指针、悬空指针或跨调用保存 inout | CFFI、unsafe 与原生故障：指针有效期 | [查看](../runtime_exceptions/README.md#81-空指针与指针有效期) |
| 原生内存遗漏释放或 double free | CFFI、unsafe 与原生故障：所有权 | [查看](../runtime_exceptions/README.md#82-原生内存所有权与重复释放) |
| ABI 不一致、回调失效或 native signal | CFFI、unsafe 与原生故障：原生崩溃 | [查看](../runtime_exceptions/README.md#83-abi回调与原生崩溃) |
| 重复栈帧后 StackOverflowError | Error、进程崩溃与平台边界：递归 | [查看](../runtime_exceptions/README.md#91-stackoverflowerror-与无限递归) |
| 无界持有后 OOM 或系统杀进程 | Error、进程崩溃与平台边界：OOM 路由 | [查看](../runtime_exceptions/README.md#92-oom-与资源耗尽路由) |
| 仅特定 SDK/target/平台异常或状态误判 | Error、进程崩溃与平台边界：平台证据 | [查看](../runtime_exceptions/README.md#93-平台差异与退出状态) |

---

## 4. 内存优化

### 4.1 问题族索引

| 问题族 | 适用范围 | 详细说明 |
|---|---|---|
| 仓颉堆、RSS 与 GC 证据 | 指标语义、多轮稳态、堆快照边界 | [进入](../memory/README.md#1-仓颉堆rss-与-gc-证据) |
| 临时对象与分配速率 | 循环临时量、重复复制、对象池边界 | [进入](../memory/README.md#2-临时对象与分配速率) |
| 集合、缓冲与容量 | 无界集合、容量高水位、缓冲复用所有权 | [进入](../memory/README.md#3-集合缓冲与容量) |
| 缓存与有界状态 | 容量与淘汰、低命中缓存、WeakRef 边界 | [进入](../memory/README.md#4-缓存与有界状态) |
| 大对象、复制与流式处理 | 整体读入、生产消费背压、多份数据表示 | [进入](../memory/README.md#5-大对象复制与流式处理) |
| 对象图、全局变量与引用关系 | 长期强引用、注册表、引用环与可达性 | [进入](../memory/README.md#6-对象图全局变量与引用关系) |
| 闭包、回调与订阅生命周期 | 捕获集合、对称注销、长期回调 | [进入](../memory/README.md#7-闭包回调与订阅生命周期) |
| Future、线程与ThreadLocal | Future 持有、线程局部状态、任务队列 | [进入](../memory/README.md#8-future线程与threadlocal) |
| Resource与句柄 | 关闭所有权、平台句柄计数 | [进入](../memory/README.md#9-resource与句柄) |
| CFFI与原生内存 | malloc/free、所有权转移、raw-data 生命周期 | [进入](../memory/README.md#10-cffi与原生内存) |

### 4.2 具体场景索引

| 可观察症状 | 场景 | 详细说明 |
|---|---|---|
| 把 macOS/Windows 的进程 RSS 当作仓颉堆已用量 | 仓颉堆、RSS 与 GC 证据：指标语义 | [查看](../memory/README.md#11-仓颉堆指标与平台-rss) |
| 只看一次 RSS 上升便声称存在泄漏 | 仓颉堆、RSS 与 GC 证据：多轮稳态 | [查看](../memory/README.md#12-多轮负载与有界稳态) |
| 未确认权限、隐私和平台便导出堆快照 | 仓颉堆、RSS 与 GC 证据：堆快照 | [查看](../memory/README.md#13-堆快照与profiler边界) |
| 循环中持续创建临时集合和中间字符串 | 临时对象与分配速率：循环临时量 | [查看](../memory/README.md#21-循环临时集合与字符串) |
| 同一数据在热路径中反复转换或 clone | 临时对象与分配速率：重复复制 | [查看](../memory/README.md#22-重复转换clone与多份副本) |
| 对象池只归还不淘汰，保留峰值对象 | 临时对象与分配速率：对象池边界 | [查看](../memory/README.md#23-对象池与过度复用) |
| ArrayList、HashMap 或任务队列单调增长 | 集合、缓冲与容量：无界集合 | [查看](../memory/README.md#31-无界集合与队列) |
| clear 后 size 为零但容量和 RSS 仍处于高水位 | 集合、缓冲与容量：容量高水位 | [查看](../memory/README.md#32-clear容量与rss高水位) |
| 复用共享缓冲时仍保留旧对象引用 | 集合、缓冲与容量：复用所有权 | [查看](../memory/README.md#33-缓冲复用旧数据与共享所有权) |
| 缓存没有容量、过期或淘汰策略 | 缓存与有界状态：容量与淘汰 | [查看](../memory/README.md#41-容量过期与淘汰) |
| 低命中缓存长期持有高基数键和值 | 缓存与有界状态：低命中与键持有 | [查看](../memory/README.md#42-低命中缓存与键持有) |
| 用 WeakRef 替代容量、过期和失效策略 | 缓存与有界状态：WeakRef 边界 | [查看](../memory/README.md#43-weakref不是缓存策略) |
| 大文件一次性整体读入内存 | 大对象、复制与流式处理：整体读入 | [查看](../memory/README.md#51-整体读入与分块处理) |
| 生产速度持续高于消费速度且队列无上限 | 大对象、复制与流式处理：背压 | [查看](../memory/README.md#52-无界批次与背压) |
| 同一内容的 String、字节和 Rune 表示同时存活 | 大对象、复制与流式处理：多份表示 | [查看](../memory/README.md#53-多种数据表示同时存活) |
| 全局变量、静态成员或单例长期持有请求数据 | 对象图、全局变量与引用关系：长期强引用 | [查看](../memory/README.md#61-全局变量静态成员与单例持有) |
| 注册表只添加不移除，父子对象相互挂接 | 对象图、全局变量与引用关系：注册表 | [查看](../memory/README.md#62-注册表父子关系与反向引用) |
| 看到引用环便直接断言仓颉 GC 无法回收 | 对象图、全局变量与引用关系：可达性 | [查看](../memory/README.md#63-引用环与可达性误判) |
| 闭包捕获整个大上下文，任务结束后仍被保存 | 闭包、回调与订阅生命周期：捕获集合 | [查看](../memory/README.md#71-闭包捕获与最小持有集) |
| 回调或订阅只注册不注销 | 闭包、回调与订阅生命周期：对称注销 | [查看](../memory/README.md#72-回调注册与对称注销) |
| 定时器、周期任务或长期回调持有旧业务上下文 | 闭包、回调与订阅生命周期：长期回调 | [查看](../memory/README.md#73-定时器周期任务与长期回调) |
| 已完成 Future 仍永久保存在历史列表 | Future、线程与ThreadLocal：Future 持有 | [查看](../memory/README.md#81-已完成future仍被保存) |
| ThreadLocal 在请求结束后没有删除值 | Future、线程与ThreadLocal：线程局部状态 | [查看](../memory/README.md#82-threadlocal跨请求持有) |
| 任务队列无界且取消请求不被协作处理 | Future、线程与ThreadLocal：队列与取消 | [查看](../memory/README.md#83-任务队列取消与背压) |
| API 返回打开的 File、流或其他 Resource，但调用方关闭责任不明确 | Resource与句柄：所有权转移 | [查看](../memory/README.md#91-resource所有权转移与关闭责任) |
| 仓颉堆稳定但文件描述符数量持续增加 | Resource与句柄：句柄计数 | [查看](../memory/README.md#92-句柄数与仓颉堆分离) |
| malloc/free 或 mallocCString/free 在异常路径不成对 | CFFI与原生内存：分配释放 | [查看](../memory/README.md#101-malloccstring与异常路径释放) |
| 借用指针被释放、所有权转移不明或跨分配器释放 | CFFI与原生内存：所有权 | [查看](../memory/README.md#102-借用转移与跨分配器) |
| raw-data 句柄未释放、C 回调越过有效期或原生 RSS 上涨 | CFFI与原生内存：跨语言生命周期 | [查看](../memory/README.md#103-raw-data回调与原生profiler) |

索引没有命中时，不要强套相似场景；按 [SKILL.md](../SKILL.md) 中的未命中规则继续诊断，也不要未经授权修改正在使用的 Skill。
