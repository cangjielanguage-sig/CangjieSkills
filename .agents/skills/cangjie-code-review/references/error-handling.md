# 错误处理审查规则

审查触发：被审代码出现 `try`/`catch`/`finally`/`throw`、`try (`、`Resource` 实现、异常定义（`Exception`/`Error` 继承）时读取本文件。

## 1. 异常体系使用

### 1.1 自定义异常继承了 Error

`Error` 只用于系统级故障（资源耗尽等），应用代码禁止继承或抛出 `Error`。自定义异常必须 `<: Exception` 或其子类。

```cangjie
// 错误：
class MyError <: Error { }            // 禁止
throw MyError()                        // throw 只允许 Exception 子类型

// 正确：
open class ParseFailure <: Exception { }
throw ParseFailure("bad input")
```

定级：**阻断**（违反语言约束，`throw Error` 无法编译；`catch (e: Error)` 语义错位）。

### 1.2 异常当控制流用

用 `throw`/`catch` 实现正常的分支逻辑（如用异常跳出循环、用异常代替返回值判断）。异常成本高且破坏调用方理解。

修复方向：可预期的「无值/失败」用 `Option<T>` 或错误码；`throw` 保留给真正的异常情况。

### 1.3 catch 顺序遮蔽

`catch` 按声明顺序匹配首个命中者。父类型（如 `Exception`）写在子类型前面会遮蔽后面的具体分支（编译器对不可达 catch 会告警）。

定级：**警告**；被遮蔽分支含不同处理逻辑 → 阻断。

## 2. 吞异常与静默失败

### 2.1 裸 `catch (_)` 吞掉所有异常

```cangjie
// 错误：异常被吞，失败无从发现
try {
    process(file)
} catch (_) {
    // 空
}
```

错误机制：任务失败被静默吞掉，后续代码基于不完整状态继续运行；排障时无任何痕迹。

修复方向：
- 能处理的具体异常 → 捕获具体类型并处理
- 不能处理 → 不捕获，让异常传播
- 必须兜底（如顶层入口）→ 记录日志（含 `e.toString()`），再决定恢复或终止

定级：空 catch 块或仅注释 → **阻断**（catch 块所在路径是错误处理路径时）/ 警告。

### 2.2 catch 后仅打日志继续执行

`catch (e: E) { log(e) }` 后函数继续按「成功」路径走（返回默认值、继续循环）。适用于可跳过的场景（逐条处理、尽力而为）则可；用于关键操作（写入、提交、计算结果）则是**警告**——调用方无法区分成功与静默失败。修复：返回 `Option`/错误码显式表达失败。

### 2.3 finally 中抛异常或做业务逻辑

`finally` 用于资源清理，不应抛出新异常（会吞掉 try 块的原异常）或执行业务逻辑（无论是否异常都会执行，语义易被误解）。

定级：**警告**；finally 中 `throw` → 阻断。

## 3. 资源管理

### 3.1 实现了 Resource 的对象未用 try-with-resources

实现了 `Resource` 接口（`isClosed()`/`close()`）的对象手动 `close()` 或根本不关 → 异常路径下泄漏。

```cangjie
// 错误：中途抛异常时 r 永不关闭
let r = openResource()
r.work()
r.close()

// 正确：自动管理，正常/异常路径都关
try (r = openResource()) {
    r.work()
}
```

定级：**警告**（资源生命周期跨函数、由调用方负责时可注明）。

### 3.2 手动 lock/unlock 无异常保护

`mtx.lock()` 与 `mtx.unlock()` 之间抛异常 → 锁永不释放。用 `synchronized(mtx) { ... }` 替代手动加锁（自动释放，含 break/continue/return/throw 退出）。

定级：**警告**；临界区内可抛异常 → 阻断。

## 4. 异常传播与边界

### 4.1 API 边界未做异常转换

库函数把内部实现异常（如 `IllegalArgumentException`）原样抛给上层应用。在 API 边界层统一捕获并转换为该模块的自定义异常（携带上下文），让调用方可以精确捕获。

定级：**建议**（公开库 API）/ 不报（内部代码）。

### 4.2 日志记录异常泄漏敏感信息

`log("failed: ${e}")` 中异常消息可能携带 SQL、路径、token。记录完整上下文但过滤敏感数据。

定级：**警告**（对外服务）/ 建议（内部工具）。

### 4.3 Future 的异常被忽略

`spawn` 产生的异常在 `Future.get()` 时重新抛出。线程结果从不 `get()` → 线程内异常静默丢失。至少一处 `get()`（或 `tryGet()` 检查），失败可观测。

定级：**警告**。

## 5. Option 与异常的选用

| 场景 | 应使用 | 反模式 |
| --- | --- | --- |
| 查找可能无结果 | `Option<T>` + `??`/if-let | 抛异常逼调用方 catch |
| 外部输入解析失败 | 返回 `?T` 或抛自定义 `ParseFailure` 供调用方捕获 | 裸 `getOrThrow()` |
| 不可恢复的编程错误（数组越界、非法状态） | 让运行时异常抛出 | 到处 catch 兜底掩盖 bug |
| 资源打开失败 | 抛具体异常（`FileOpenException` 类）携带路径上下文 | 吞掉返回 null 式默认值 |
