# 冒烟测试结果：user_service.cj 审查

按 SKILL.md 流程执行：前置检查（文件模式、cjlint/cjfmt 不可用 → 降级纯人工）→ 通读路由（命中 correctness/error-handling/concurrency/security/performance/maintainability 六域）→ 逐域审查 → 汇总。

## 审查结果：user_service.cj

审查范围：src/user_service.cj（1-86 行）
审查方式：纯人工（cjlint/cjfmt 不在 PATH）

### 阻断（必须修复后合入）

- [L18] `getOrThrow()` 用在 `loadUser()` 的返回值上，而该函数对 id≠1 返回 None
  原因：None 时抛 NoneValueException，查询无结果即崩溃（correctness.md 1.1）
  建议：业务有默认值时 `loadUser(id) ?? "unknown"`；需分支处理时用 `if (let Some(user) <- loadUser(id))`
- [L20] `user ?? "unknown" != "Alice"` 混用 `??` 与 `!=` 未加括号
  原因：`??` 优先级最低，实际解析为 `user ?? ("unknown" != "Alice")`，条件语义反转（correctness.md 1.3）
  建议：`if ((user ?? "unknown") != "Alice")`
- [L30] 顶层未持锁调用 `mtx.condition()`
  原因：抛 IllegalSynchronizationStateException，模块初始化直接失败（concurrency.md 2.2）
  建议：`let cond = synchronized(mtx) { mtx.condition() }`
- [L35] `count = count + 1` 被 spawn 的线程访问，无任何同步保护
  原因：数据竞争，计数结果不确定（concurrency.md 1.1）
  建议：改 `let count = AtomicInt64(0)` + `fetchAdd(1)`；或 `synchronized(mtx)` 包裹读写
- [L40] `cond.wait()` 用 `if` 而非 `while` 包裹
  原因：虚假唤醒后条件未必成立即继续执行（concurrency.md 2.1）
  建议：`while (!ready) { cond.wait() }`
- [L51-52] `userInput` 直接拼进命令字符串后执行
  原因：命令注入——输入含 `;` 等元字符可执行任意命令（security.md 1.1）
  建议：白名单校验 + 参数化执行 API，不经 shell 拼接
- [L53-54] `/data/` + userInput 拼接后读文件
  原因：路径穿越——`../../etc/passwd` 可逃出预期目录（security.md 1.2）
  建议：规范化路径后校验 `startsWith("/data/")`；拒绝绝对路径与 `..`
- [L50] 硬编码 token `sk-live-abc123def456`
  原因：凭据入库，泄露即失陷（security.md 4.1，G.OTH.02）
  建议：删除，改环境变量/安全配置注入
- [L~82 `class MyErr <: Error`] 自定义异常继承 Error
  原因：违反语言约束——Error 仅用于系统级故障，应用代码不得继承；throw Error 无法编译（error-handling.md 1.1）
  建议：`class MyErr <: Exception { }`

### 警告（应尽快修复）

- [L55] 日志输出 `token=${token}` 明文敏感数据
  原因：凭据进日志，日志聚合后扩散面不可控（security.md 1.3，G.OTH.01）
  建议：只记 user id 等必要字段，脱敏
- [L62] 循环内 `s = s + n + ","` 字符串拼接
  原因：n 次拼接产生 n 个中间字符串，O(n²) 分配（performance.md 3.1）
  建议：`StringBuilder` + append
- [L68-73] `findDuplicate` 双层循环线性查找
  原因：O(n*m)；规模大时显著退化（performance.md 1.2）
  建议：先 `let bset = HashSet<String>()` 收集 b，再单层循环 `bset.contains`
- [L79] `for (ch in name)` 以为在数字符，实际迭代 UTF-8 字节
  原因：String 是 Collection<Byte>；中文名"张三"得 6 而非 2（correctness.md 3.1）
  建议：`for (r in name.runes())`
- [L9] 模块级 `var globalConfig` 全局可变状态
  原因：多处散落的可变全局难以追踪修改方（maintainability.md 4.3）
  建议：封装配置类或依赖注入
- [L84 空 `catch (_) {}`] 裸 catch 吞掉所有异常
  原因：任务失败被静默吞掉，无痕迹可排查（error-handling.md 2.1）
  建议：捕获具体类型；必须兜底时记日志再决策
- [L86 手动 w.close()] Worker 实现 Resource 但未用 try-with-resources
  原因：work() 中途抛异常时 close 不会执行，资源泄漏（error-handling.md 3.1）
  建议：`try (w = Worker()) { w.work() }`
- [L33-42] spawn 的 Future 从未 get()
  原因：线程异常静默丢失；main 退出时未完成的线程被杀（concurrency.md 4.1/4.2）
  建议：持有 Future 并 get()；批量用 SyncCounter 汇合

### 建议（可选改进）

- [L12] `loadUser` 返回类型建议显式标注 `?String` 已满足；无
- [全文件] 函数均缺文档注释；按内部模块可后补
- [L59] buildReport 参数可加 `where` 过滤空串的说明性注释（意图不清时）

### 兼容性结论
非 diff 模式，不适用。

## 总结

问题集中在三类：Option 解包误用（2 处阻断）、并发原语使用顺序错误（3 处阻断）、外部输入信任链完全缺失（注入/穿越/硬编码凭据 3 处阻断）。修复优先级：先堵安全三连（exportData 整函数需要重写），再修并发初始化路径（L30 会导致模块加载即崩），最后清理正确性与性能项。
