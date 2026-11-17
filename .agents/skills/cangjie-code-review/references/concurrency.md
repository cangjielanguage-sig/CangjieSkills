# 并发审查规则

审查触发：被审代码出现 `spawn`、`Mutex`、`synchronized`、`Condition`、`Atomic*`、`Future`、`ThreadLocal`、共享可变状态被多线程访问的迹象时读取本文件。

背景：仓颉采用 M:N 线程模型（语言线程调度到 OS 线程）。`spawn` 创建语言线程，主线程退出时未完成的线程被直接杀死。

## 1. 共享可变状态保护

### 1.1 无同步保护的共享可变访问

多线程读写同一 `var` 全局变量、`class` 实例字段、静态成员，且访问点（含 spawn 的 lambda 捕获）无 `Mutex`/`synchronized`/原子保护 → 数据竞争，结果不确定。

```cangjie
// 错误：count 被多线程递增，无保护
var count = 0
for (i in 0..10) {
    spawn { => count++ }
}

// 正确（计数场景用原子）：
import std.sync.*
let count = AtomicInt64(0)
for (i in 0..10) {
    spawn { => count.fetchAdd(1) }
}

// 正确（复杂临界区用锁）：
let mtx = Mutex()
var data = 0
spawn { =>
    synchronized(mtx) { data = data + 1 }
}
```

检查方法：找 `var` 声明的全局量与被 spawn 捕获的可变对象，核对每个读写点是否在保护区内。

定级：**阻断**。

### 1.2 check-then-act 竞态

「先检查再行动」的两步操作之间状态可被其他线程改变：

```cangjie
// 错误：if 检查与 doAction 之间，flag 可被其他线程改回 false
if (!flag.load()) {
    flag.store(true)
    doAction()
}

// 正确：CAS 原子地完成「检查并设置」
if (flag.compareAndSwap(false, true)) {
    doAction()
}
```

同类形态：`map.containsKey(k)` 后再 `map.put(k, ...)`（用并发集合或锁内完成）；`if (x != null)` 后再解引用共享引用。

定级：**阻断**（TOCTOU 类错误，难复现）。

### 1.3 锁对象保护范围错位

- 用实例锁保护静态/全局数据（多个实例各有各的锁，数据没锁上）
- 用不同 Mutex 保护同一数据（两个入口各持一把锁，交叉访问仍竞争）

检查方法：对每个共享数据项，列出所有访问点，确认全部使用**同一把**锁，且锁的层级与数据的层级一致（静态数据用全局锁）。

定级：**阻断**。

### 1.4 锁泄漏到外部（G.CON.01）

把内部 `Mutex` 实例通过 `public` 成员暴露，外部代码可自行加锁，破坏内部同步协议。锁字段保持 `private`。

定级：**警告**。

## 2. Condition 使用

### 2.1 wait() 未包在 while 循环中

`Condition.wait()` 允许虚假唤醒；唤醒后条件未必成立。必须用 `while` 重新检查条件：

```cangjie
synchronized(mtx) {
    while (!ready) {          // 错误写法：if (!ready) cond.wait()
        cond.wait()
    }
    // 条件成立后的处理
}
```

定级：**阻断**。

### 2.2 condition() 在未持锁状态调用

`mtx.condition()` 必须在持有 `mtx` 锁时调用，否则抛 `IllegalSynchronizationStateException`。典型错误：顶层初始化 `let cond = mtx.condition()`。

```cangjie
// 错误：顶层直接调用
let mtx = Mutex()
let cond = mtx.condition()      // 运行时异常

// 正确：在 synchronized 块中创建
let cond = synchronized(mtx) { mtx.condition() }
```

wait/notify/notifyAll 也必须在持有对应锁时调用。

定级：**阻断**。

### 2.3 notify 与 wait 的条件变量不是同一个

一个 Mutex 可创建多个 Condition。生产者 `notify()` 的 Condition 与消费者 `wait()` 的不是同一实例 → 永远等不到通知。确认双方引用同一 `Condition` 对象。

定级：**阻断**。

## 3. 锁的获取与释放

### 3.1 手动 lock/unlock 不配对或无异常保护

`lock()` 后中途 `return`/`throw` 没走到 `unlock()`；重入计数不匹配（`lock()` 两次 `unlock()` 一次，锁未真正释放）。未持锁调用 `unlock()` 直接抛 `IllegalSynchronizationStateException`。

修复方向：优先 `synchronized(mtx) { ... }`（自动释放，含一切退出路径）；必须手动时用 try-finally 保证配对。

定级：**警告**；临界区可抛异常 → 阻断。

### 3.2 多锁交叉获取顺序不一致

两把锁 A、B，一处按 A→B 获取，另一处按 B→A → 死锁。约定全局一致的获取顺序并审查所有多锁路径。

定级：**阻断**。

### 3.3 tryLock() 返回值被忽略

`tryLock()` 返回 `Bool`，失败不抛异常。`mtx.tryLock()` 后直接进临界区 = 未持锁访问。

定级：**阻断**。

### 3.4 锁内做长耗时操作

临界区内调用 IO、sleep、网络请求 → 其他线程长时间阻塞。把不变计算、IO 移出临界区，只保护共享状态读写。

定级：**警告**。

## 4. 线程生命周期

### 4.1 主线程退出前 Future 未 get()

`spawn` 的线程在主线程退出时被杀死，未完成的工作静默丢失。

```cangjie
// 错误：main 可能在 spawn 体执行完前退出
main() {
    spawn { => writeLog() }
    return 0      // writeLog 可能没执行
}

// 正确：等待完成
main(): Int64 {
    let f = spawn { => writeLog() }
    f.get()
    return 0
}
```

批量场景用 `SyncCounter(n)` + `waitUntilZero()` 汇合。

定级：**警告**（后台保活型任务可注明豁免）。

### 4.2 线程异常无出口

线程体抛出的异常只在 `Future.get()` 时重抛。从不 `get()` → 异常静默丢失，线程死掉无人知晓。至少一处 `get()` 或注册 `Thread.handleUncaughtExceptionBy`。

定级：**警告**。

### 4.3 cancel() 被当作强制终止

`Future.cancel()` 只是发协作式取消请求；线程不检查 `Thread.currentThread.hasPendingCancellation` 就继续跑。需要可取消的任务，线程体内应周期性检查取消标志。

定级：**建议**（审查时确认取消语义是否被误解）。

### 4.4 外部阻塞调用占用语言线程

FFI/IO 长时间阻塞会占住整个原生线程，阻止其调度其他语言线程，降低整体吞吐。审查 FFI 调用与重 IO 循环的位置与时长预期。

定级：**警告**（M:N 模型特有陷阱）。

## 5. 并发工具选型

| 场景 | 推荐 | 反模式 |
| --- | --- | --- |
| 简单计数/标志 | `AtomicInt64` / `AtomicBool`（fetchAdd/compareAndSwap） | 用 Mutex 保护单个 Int |
| 复杂临界区 | `synchronized(mtx)` | 手动 lock/unlock |
| 多线程完成汇合 | `SyncCounter` + `waitUntilZero()` | 轮询共享变量 |
| 并发容器 | `std.collection.concurrent`（ConcurrentHashMap 等） | 手动加锁包普通 HashMap |
| 线程私有状态 | `ThreadLocal<T>` | 用全局 map 手动区分线程 |
| 读多写少配置 | 不可变数据（`let`）整体替换 | 细粒度锁保护可变配置 |
| AtomicReference 的 CAS | 对象同一性比较（非值相等） | 当成值比较用 |

AtomicReference 细则：`compareAndSwap` 比较的是**对象引用同一性**；依赖值相等的场景（如「值还是旧配置就换成新的」）会误判。需要值语义时在锁内比较或用版本号方案。
