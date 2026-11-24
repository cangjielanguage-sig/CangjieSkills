# 生命周期与优雅下线

> 参考实现没有把进程信号接到服务器关闭流程。部署时应区分服务器关闭回调、进程终止与编排系统摘流量。

## 服务器生命周期

| 动作 | 语义 |
| --- | --- |
| `serve()` | **阻塞**当前线程直到服务关闭。测试里必须 `spawn` |
| `afterBind(cb)` | 绑定完成后回调。端口 0 时只有到这里才能读到真实端口；就绪标志在这里翻真 |
| `onShutdown(cb)` | 关闭时回调 |
| `close()` | 立即关闭 |
| `closeGracefully()` | 等待进行中的请求完成后关闭 |

正常启动顺序：加载配置 → 建 logger → `buildApp` → 注册 `afterBind` / `onShutdown` → `serve()`。见 [`main.cj`](../../case-studies/cjweb/src/main.cj)。

## 示例环境中的 SIGTERM 行为

在[示例环境](../../case-studies/cjweb/README.md#示例环境)中，对运行中的案例进程发 SIGTERM 后，`onShutdown` 回调**没有**执行，进程直接终止。

`Server` 的关闭方法与 `onShutdown` 回调本身不会替参考实现接入进程信号。直接终止进程会切断在途请求；不能把注册关闭回调当作完成了进程级下线处理。

## 滚动更新中的摘流量

应用可以通过显式关闭流程停止接收新请求，并等待在途请求完成。部署时可用 `preStop` 给流量摘除和请求完成预留时间。以下是 Pod 配置片段。

```yaml
spec:
  terminationGracePeriodSeconds: 30
  containers:
    - name: cjweb
      lifecycle:
        preStop:
          exec:
            command: ["sh", "-c", "sleep 15"]
```

配合就绪探针和部署平台的流量摘除机制使用。摘流量传播期间仍可能有新请求到达。按实测的传播延迟与在途请求耗时设置等待时间，并为应用关闭留出余量。

上线前用持续请求配合进程终止测试，核对摘流量生效时间、在途请求完成情况和关闭回调。替换部署平台、负载均衡或 SDK 版本后重新验证。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 以为 `onShutdown` 会在 SIGTERM 时执行 | 滚动更新切断在途请求，且没有任何日志说明发生了什么 |
| 只配 `terminationGracePeriodSeconds` 不配 `preStop` | 宽限期对没接信号的进程毫无作用 |
| 在测试里不 `spawn` 就调 `serve()` | 测试永久挂起 |
| 用 `sleep` 代替 `afterBind` 等待绑定 | 端口 0 时读到 0，或偶发连接被拒 |
