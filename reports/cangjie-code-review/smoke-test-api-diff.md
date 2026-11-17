# 冒烟测试结果：api.cj diff 兼容性审查

按 SKILL.md 流程执行：diff 模式 → 前置检查（取 `git show HEAD~1:src/api.cj` 获得旧声明）→ 加载 compatibility.md → 按 0.1 判定兼容性敏感 → 逐条对照矩阵 → 兼容性结论。

## 审查结果：api.cj（v1.0 → v2.0）

审查范围：git diff HEAD~1 -- src/api.cj
审查方式：纯人工（cjlint/cjfmt 不可用）；兼容性结论基于完整旧版上下文（git show 取得）

### 阻断（必须修复后合入）

- [src/api.cj L5 `parse`] 公开函数新增命名参数 `retry!: Bool = false`（即使带默认值）
  原因：不兼容——mangle name 变化引发旧二进制链接失败；函数类型变化破坏一等公民用法（compatibility.md 3.2「新增参数」）
  建议：保持签名不变；新能力开新函数名（如 `parseWithRetry`）

### 警告（应尽快修复）

- [src/api.cj L~9 `Config`] public struct 新增实例成员变量 `port: Int64`
  原因：不兼容——struct 内存 size 变化，ABI 破坏；已编译二进制读取越界内存（compatibility.md 3.3「新增实例成员变量」）
  建议：若必须加字段，改 class（堆分配布局由运行时管理）；或发布 major 版本并公告迁移
- [src/api.cj `oldApi` 被删除] public 函数 `oldApi(): Int64` 整体移除
  原因：不兼容——调用方重编译失败；已编译二进制符号链接失败（compatibility.md 1 通用矩阵「删除」）
  建议：恢复声明并按两阶段流程废弃：先 `@Deprecated[strict: false]` 告警缓冲，若干版本后才 `strict: true`，最后删除
- [src/api.cj `calc`] 函数从无标记改为 `@Frozen`，且函数体 `x * 2` → `x * 3`
  原因：不兼容——@Frozen 函数体改动会使跨包内联固化了旧结果的应用二进制行为不一致（compatibility.md 2.3）
  建议：新增 @Frozen 标记本身视为重新定义内联契约；函数体行为变更不应在 @Frozen 函数上进行
- [src/api.cj `version` 被注释] public 全局变量 `version` 被删除（同 diff 中以 @Deprecated[strict: true] 重声明到注释行——按删除处理）
  原因：不兼容——删除 public 全局变量，使用方编译失败、二进制符号链接失败（compatibility.md 1 通用矩阵）
  建议：同 oldApi，走两阶段废弃

### 建议（可选改进）

无。

### 兼容性结论

本次 diff 判定：**存在兼容性破坏**（4 项不兼容，1 项待确认）。

| 变更 | 结论 | 依据 |
| --- | --- | --- |
| `parse` 新增参数（带默认值） | ❌ 不兼容 | 3.2 函数·新增参数 |
| `Config`(struct) 新增实例成员变量 `port` | ❌ 不兼容（ABI） | 3.3 struct·新增实例成员变量 |
| 删除 `oldApi` | ❌ 不兼容 | 1 通用矩阵·删除 |
| `calc` 新增 @Frozen 并改函数体 | ❌ 不兼容 | 2.3 @Frozen 函数体 |
| 删除 `version` | ❌ 不兼容 | 1 通用矩阵·删除 |
| 新增 `@Deprecated[strict: true]` 于 `version`（若未删除） | ❌ 不兼容 | 2.1 跳过 strict: false 缓冲期 |

合规路径建议：oldApi 与 version 若确需废弃，先 `@Deprecated[strict: false]` 发布告警版本 → 给足缓冲期（跨 ≥2 个 minor 版本）→ `strict: true` → 下个大版本删除。

## 总结

4 个 public API 变更全部踩中兼容性红线，且 `parse` 的「带默认值加参数」是最高频误判形态（直觉无害、实际 ABI+源双破坏）。本次变更若无 major 版本号与迁移公告不可发布。
