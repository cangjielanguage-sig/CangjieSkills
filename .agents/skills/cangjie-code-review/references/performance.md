# 性能审查规则

审查触发：被审代码出现循环内集合操作、频繁分配/拷贝、大对象传值、字符串 `+` 拼接、递归、热路径（高频调用）时读取本文件。

原则：性能发现只报**有证据的退化**（复杂度可分析、重复次数可量化），不做无凭据的「可以更快」式建议。冷路径（初始化、一次性逻辑）不报性能问题。

## 1. 循环体

### 1.1 循环内不变计算未外提

每次迭代重复计算与循环变量无关的表达式（`arr.size` 之外的查找、构造、正则编译、config 解析）。

```cangjie
// 错误：每次迭代重新构造/查找
for (item in items) {
    let rule = parseRule(configText)   // 不变，应外提
    if (rule.matches(item)) { ... }
}

// 正确：
let rule = parseRule(configText)
for (item in items) {
    if (rule.matches(item)) { ... }
}
```

定级：**警告**（大循环/热路径）/ 建议（小循环）。

### 1.2 循环内嵌套查找（O(n²) 形态）

```cangjie
// 错误：O(n*m)，内层线性查找
for (a in listA) {
    if (listB.contains(a)) { ... }    // contains 每次线性扫
}

// 正确：先建索引，O(n+m)
let bset = HashSet<M>()
for (b in listB) { bset.add(b) }
for (a in listA) {
    if (bset.contains(a)) { ... }
}
```

判断标准：内外层规模都可能 >1000 时按查找结构（HashMap/HashSet）重构；元素明确少量（枚举级配置表）不报。

定级：**警告**。

### 1.3 循环内追加无预分配

已知最终长度的收集循环用动态追加（ArrayList.add 循环 N 次），可预分配 `Array(n, repeat:)` 或 `ArrayList(capacity:)`。仅在大 N（>1万）时报。

定级：**建议**。

## 2. 拷贝与传值

### 2.1 大 struct 按值频繁拷贝

仓颉 `struct` 是值语义：赋值、传参、返回都整份拷贝。大 struct（含 Array/多字段嵌套）在热路径按值传递 → 每次调用整份复制。

```cangjie
struct BigConfig {                    // 假设含大 Array 字段
    var entries: Array<Entry>
}

// 错误：热路径每次调用拷贝整个 entries
func use(cfg: BigConfig) { ... }

// 正确：只传需要的部分，或改 class（引用语义），或传切片
func use(cfg: &BigConfig) { ... }      // 按引用语义声明
```

检查方法：找 >3 字段或含 Array/String 的 struct 在函数签名按值出现且调用频度高。

定级：**警告**（热路径）/ 建议（冷路径）。

### 2.2 VArray 大尺寸赋值

`VArray<T, $N>` 赋值时整份复制（值类型数组）。大 VArray 在循环里反复赋值 → 每轮全量拷贝。大 VArray 应避免循环内重复赋值/传值。

### 2.3 集合元素整取整还

只需要一个字段却把整个元素取出再取字段、或为读一个值而 clone 整个集合。改为引用/视图/按需读取。

定级：**建议**。

## 3. 字符串

### 3.1 循环内 `+` 拼接字符串

```cangjie
// 错误：n 次拼接产生 n 个中间字符串
var s = ""
for (line in lines) {
    s = s + line + "\n"
}

// 正确：StringBuilder 复用缓冲
let sb = StringBuilder()
for (line in lines) {
    sb.append(line)
    sb.append("\n")
}
let s = sb.toString()
```

定级：循环规模 >100 → **警告**；少量拼接 → 不报（可读性优先）。

### 3.2 重复 parse/toString 往返

同一数据在循环里反复 `toString()` → `parse` 往返。缓存原始形态。

## 4. 递归与算法

### 4.1 无界/深递归

递归深度由外部输入决定（解析嵌套结构）而无深度限制 → 栈溢出（对应 PARSE-005 安全问题）。改为显式栈迭代或加深度上限。

定级：**警告**（兼安全）。

### 4.2 重复子问题递归（无记忆化）

朴树形递归对相同输入重复计算（斐波那契式）。热路径加 memo。仅在有实际重复计算证据时报，不猜测。

## 5. 并发与 IO

### 5.1 串行可并行化的独立 IO

多个互不依赖的 IO/网络请求逐个同步执行。有并发收益（数量多、单个慢）时用 spawn 并行 + `SyncCounter`/`Future.get()` 汇合。数量少（≤3）或共享资源受限时不报。

定级：**建议**。

### 5.2 锁粒度过粗（性能向）

单个 Mutex 保护整个大对象的所有操作，导致读操作也互斥。读多写少时考虑并发集合或细化锁。与 concurrency.md 3.4（锁内长耗时）配合检查。

定级：**建议**（先确认无正确性问题）。

### 5.3 忙等待轮询

```cangjie
// 错误：自旋轮询消耗 CPU
while (!ready) { }                     // 空转

// 正确：条件变量等待
synchronized(mtx) {
    while (!ready) { cond.wait() }
}
```

定级：**警告**。

## 6. 集合选型

| 场景 | 推荐 | 反模式 |
| --- | --- | --- |
| 按值查找（contains） | `HashSet` | `Array`/`ArrayList` 线性扫 |
| 按 key 存取 | `HashMap` | 平行双 Array 遍历配对 |
| 有序遍历 + 频繁中间插入删除 | `ArrayList` + 明确理由 | 大 Array 反复整体移位 |
| 固定长度数值缓冲 | `VArray`/`Array` | ArrayList（装箱开销） |
| 追加构建 | `ArrayList`/`StringBuilder` | `+` 拼接/反复 copy |

定级：选型不当且规模大 → **警告**；小规模 → 不报。
