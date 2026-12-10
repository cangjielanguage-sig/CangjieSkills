# 配置管理

> 源码见 [`config/config.cj`](../../case-studies/cjweb/src/config/config.cj)，测试见 [`config/config_test.cj`](../../case-studies/cjweb/src/config/config_test.cj)。

## 来源抽象，而不是到处读环境变量

```cangjie
public interface ConfigSource { func get(key: String): ?String }
public class EnvSource <: ConfigSource   // 生产：进程环境
public class MapSource <: ConfigSource   // 测试：注入，不污染进程环境
```

好处直接体现在测试上：7 个配置测试全部用 `MapSource` 驱动，**没有任何一个测试改过进程环境变量**。改进程环境的测试在并行执行时会互相干扰，且失败后污染残留。

## 启动期一次性校验，错误一起报

```cangjie
public func loadConfig(src: ConfigSource): AppConfig   // 失败抛 ConfigException
```

四条规则：

1. **所有错误一起收集再抛**，不是遇到第一个就退出。运维改一次配置就能全改对，而不是重启三次。测试 `allErrorsAreReportedTogether` 断言三个错误字段同时出现在异常消息里。
2. **空白值等同未设置**，回落默认值（`APP_HOST="   "` → `127.0.0.1`）。编排系统模板渲染出空串是常态。
3. **枚举值白名单**（`APP_ENV` 只能 dev/test/prod，日志级别只能 trace…error）。拼错立即失败，而不是静默走默认值——「为什么线上是 debug 日志」这类问题极难查。
4. **范围校验**（端口 0..65535，超时和大小必须为正）。

实现骨架：

```cangjie
let errors = ArrayList<String>()
let appEnv = readString(src, "APP_ENV", "dev")
if (appEnv != "dev" && appEnv != "test" && appEnv != "prod") {
    errors.add("APP_ENV: 只能是 dev/test/prod（实际值 \"${appEnv}\"）")
}
// … 其余各项同样只往 errors 里加，不提前 return
if (errors.size > 0) { throw ConfigException("配置校验失败: ${joinLines(errors)}") }
```

## 启动失败的表现

```console
$ APP_PORT=99999 ./main
[FATAL] 配置校验失败: APP_PORT: 必须在 0..65535 之间（实际值 99999）
$ echo $?
78
```

- 错误走 **stderr**，不是 stdout。stdout 是结构化日志通道，混进人类可读的致命错误会破坏日志摄取。
- 退出码用 `78`（`EX_CONFIG`），与「运行中崩溃」区分开，编排系统据此判断是配置问题还是程序问题——配置问题重启一万次也没用，应该停止重试并告警。
- **绝不带着半截配置启动。**

## 脱敏

配置摘要是集中出口，禁止直接打印整个环境：

```cangjie
public func redactedSummary(cfg: AppConfig): String
// env=prod addr=127.0.0.1:18080 log=info maxBody=1048576
```

测试 `summaryDoesNotLeakWholeEnvironment` 断言同环境中的 `SECRET_TOKEN` 不会出现在摘要里。只要「打印配置」这件事只有这一个函数能做，脱敏就是可审计的。

## 配置项清单

| 环境变量 | 默认 | 说明 |
| --- | --- | --- |
| `APP_ENV` | `dev` | dev/test/prod，决定日志格式 |
| `APP_HOST` | `127.0.0.1` | 容器内必须显式设为 `0.0.0.0` |
| `APP_PORT` | `8080` | 0 表示随机端口（测试用） |
| `APP_LOG_LEVEL` | `info` | trace/debug/info/warn/error |
| `APP_READ_HEADER_TIMEOUT_MS` | `5000` | 防慢速请求头攻击 |
| `APP_WRITE_TIMEOUT_MS` | `10000` | 写响应超时 |
| `APP_MAX_BODY_BYTES` | `1048576` | **对外承诺**的请求体上限；引擎上限另设更大值作硬兜底 |

## 典型错误

| 错误 | 后果 |
| --- | --- |
| handler 里现读环境变量 | 配置错误在第一个请求时才暴露，且无法在测试中注入 |
| 遇到第一个错误就退出 | 运维需要多次重启才能改对全部配置 |
| 把整个环境打进启动日志 | 凭据泄露到日志系统 |
| 非法枚举值静默走默认 | 线上行为与预期不符且无迹可循 |
| 配置错误走 stdout + 退出码 0 | 编排系统认为启动成功，反复拉起失败实例 |
