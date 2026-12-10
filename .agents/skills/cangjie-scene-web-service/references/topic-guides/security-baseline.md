# 安全基线

> 参考实现包含下列基础防护；认证、限流、Host 校验和 TLS 不在案例实现范围内。

## 参考实现中的基础防护

| 项 | 措施 |
| --- | --- |
| 响应头 | `X-Content-Type-Options: nosniff`、`Cache-Control: no-store` |
| 请求体上限 | 应用层 + 引擎层双限，见[错误契约](./error-contract.md) |
| 慢速攻击 | `readHeaderTimeout` / `writeTimeout` 显式设置 |
| 错误信息泄露 | `publicMessage` / `internalDetail` 分离，异常原文不进响应 |
| 日志脱敏 | 配置摘要集中出口，禁止打印整个环境 |

## 超时必须显式设置

```cangjie
.readHeaderTimeout(Duration.millisecond * cfg.readHeaderTimeoutMs)
.writeTimeout(Duration.millisecond * cfg.writeTimeoutMs)
```

不设 `readHeaderTimeout` 就是对 Slowloris 类攻击门户大开：攻击者用极少资源占满连接池。这两个值应该来自配置而不是硬编码，因为合理值取决于部署位置（网关后 vs 直接暴露）。

## 安全响应头作为中间件

放在 `errorMapper` 外侧，这样错误响应也带上这些头：

```cangjie
router.use(securityHeaders())
router.use(errorMapper(metrics))
```

顺序反了的话，异常路径的响应会缺头——而攻击往往正是走异常路径。

## 应用接入边界

参考实现不提供 Host 校验、认证鉴权、限流、HTTPS / mTLS 配置或协程池拒绝的专门处理。对外提供服务前，应结合部署边界补齐所需保护，并覆盖拒绝请求、权限失败和过载路径；不要把案例中的基础防护当成完整的上线保障。

## 认证中间件的位置

插在 `errorMapper` 内侧、业务 handler 外侧：

```text
accessLog → metrics → securityHeaders → errorMapper → auth → handler
```

- 在 `errorMapper` 内侧：认证失败抛 `Unauthenticated`，由统一映射成 401 + 标准错误体，不需要自己写响应。
- 在 handler 外侧：所有业务路由自动受保护，不会因为新增路由时忘记加而漏掉。
- 健康检查与指标端点需要豁免，通过路由分组或在中间件里按路径白名单处理——**白名单要显式列举，不要用前缀匹配**。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 不设 `readHeaderTimeout` | 慢速攻击占满连接池 |
| 把异常堆栈回给调用方 | 泄露内部路径、依赖版本、SQL 结构 |
| 安全头中间件放在错误映射内侧 | 异常路径响应缺头 |
| 认证中间件放在最外层 | 401 不走统一错误体，格式分裂 |
| 用前缀匹配做认证豁免 | `/healthz-admin` 这类路径意外豁免 |
| 把「参考实现能跑」当成「安全基线达标」 | 无认证无限流的服务直接暴露公网 |
