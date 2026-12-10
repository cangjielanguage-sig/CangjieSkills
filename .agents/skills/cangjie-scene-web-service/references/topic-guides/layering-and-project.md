# 分层与项目骨架

> 参考实现见 [`case-studies/cjweb`](../../case-studies/cjweb/README.md)。

## 依赖方向

依赖只能向下，禁止反向和跨层回指：

```text
main.cj      进程入口：加载配置 → 建日志 → 组装 → serve
app.cj       组合根：唯一知道「谁依赖谁」的地方
api          HTTP 适配：解析入参 / 调服务 / 序列化响应
service      业务规则与错误语义
store        持久化 / 仓储
domain       实体与领域校验（不认识 HTTP / JSON / stdx）

横切：web（路由、中间件、上下文、错误→HTTP 映射、指标）
      errors（与协议无关的错误模型）
      config（配置加载与校验）
```

四条硬规则：

1. **`domain` 不认识 HTTP、JSON、stdx。** 领域校验返回 `(字段, 问题)` 列表，由上层决定它是 400 还是别的。见 [`domain/user.cj`](../../case-studies/cjweb/src/domain/user.cj)。
2. **`errors` 不认识 HTTP。** 它只定义错误分类，状态码映射独占在 `web` 层。这样 service 抛错不依赖 web，也不会出现「业务代码里写死 404」。
3. **`api` 层不含业务判断。** 只做解析入参、调服务、序列化三件事。任何涉及业务含义的 `if` 都该下沉到 service。
4. **组合根唯一。** 除 `app.cj` 外任何文件都不自己 new 依赖。

## 为什么这个方向值钱

不是洁癖，是三个具体收益：

- **可单测。** `domain`/`service`/`config`/路由匹配都不依赖 HTTP，所以能脱离服务器快速单测。参考实现 43 个测试里 27 个不起服务器，只有真正需要验证协议行为的 16 个才付出起服务器的代价。
- **可复用。** service 不接触 `HttpContext`，同一套业务规则可以被 CLI、定时任务复用。
- **错误语义不被传输层绑架。** service 抛 `NotFound`，映射成 404 还是 gRPC 的 `NOT_FOUND` 是 web 层的事。

## 包与目录

cjpm 的硬性规则（详见 `cangjie-package-manage`）：包名必须与目录路径一致（`src/web/` → `package cjweb.web`），每一级有效包目录必须直接含 `.cj` 文件，否则子目录不会被扫描。

```text
cjweb/
├── cjpm.toml
└── src/
    ├── main.cj / app.cj / app_test.cj        package cjweb
    ├── config/config.cj                      package cjweb.config
    ├── errors/errors.cj                      package cjweb.errors
    ├── web/{problem,context,router,middleware,metrics}.cj
    ├── domain/user.cj
    ├── store/user_store.cj
    ├── service/user_service.cj
    └── api/{user_api,system_api}.cj
```

## `cjpm.toml`

```toml
[package]
  name = "cjweb"
  version = "0.1.0"
  output-type = "executable"
  compile-option = ""
  cjc-version = "1.0.5"

[dependencies]

[target.x86_64-unknown-linux-gnu]
  [target.x86_64-unknown-linux-gnu.bin-dependencies]
    path-option = ["${CJWEB_STDX_DIR}"]
```

> **`cjc-version` 必填。** 缺这个字段会得到 `Error: the 'cjc-version' field in ./cjpm.toml can't be empty`，构建根本起不来。`cangjie-stdx/config` 的速查模板没有这一行，照抄会失败。

构建前将 `CJWEB_STDX_DIR` 设置为本机 stdx 动态库目录。目标平台段名要与 `cjc -v` 输出的 target 一致。

## 组合根写法

[`app.cj`](../../case-studies/cjweb/src/app.cj) 里 `buildApp(cfg, logger)` 做四件事，顺序固定：

1. 构造无依赖的横切对象（指标、就绪标志、仓储、服务）。
2. 构造路由器，**按顺序 `use` 中间件**——顺序即语义，见[路由与中间件](./routing-and-middleware.md)。
3. 挂载各 API 模块的路由（`UserApi(service).mount(router)`）。
4. 构造 `Server`，把路由器作为 `distributor` 传入，并显式设置超时与上限。

`buildApp` 返回一个持有 server / router / metrics / readiness / service 的 `App`，端到端测试可以直接拿到这些内部对象做断言，不需要另开一套装配路径。

## 验证方式

```bash
cjpm build -V          # 看包编译顺序是否符合依赖方向
```

步骤 2 与步骤 4 的门禁是扫 `src/**/*.cj` 的 `package` 与 `import`：`domain` / `service` / `store` 不得引入 HTTP、JSON、stdx；依赖不得反向（例如 service 引入 api、domain 引入 web）。有理由放宽某层外部禁令时必须写明原因，不要默许。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| service 层直接返回 HTTP 状态码 | 业务规则与传输协议焊死，换协议或复用到 CLI 时全部重写 |
| handler 里 new 依赖 | 无法注入测试替身，组合根形同虚设 |
| 所有代码堆在 root 包 | 依赖方向无法约束，单测必须起服务器 |
| `errors` 依赖 `web` | service 抛错要 import web，循环依赖 |
