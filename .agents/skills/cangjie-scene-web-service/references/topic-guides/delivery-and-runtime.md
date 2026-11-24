# 交付与运行时

> 本篇产物名、库清单和体积来自[示例环境](../../case-studies/cjweb/README.md#示例环境)，适用于该 Linux x86_64 案例。更换 SDK、stdx、链接方式或平台后，应重新检查产物与运行依赖。

## 构建产物名是 `main`，不是包名

```console
$ cjpm build && ls target/release/bin/
cjweb.cjo   main
```

**所有部署脚本、Dockerfile `CMD`、systemd `ExecStart` 都要用 `main` 这个名字**，或者构建后显式改名。这条最容易在「本地能跑、容器起不来」时浪费半天。

## 动态链接的运行时依赖

```console
$ env -u LD_LIBRARY_PATH ldd target/release/bin/main | grep -c "not found"
15
```

13 个 stdx 库 + 2 个仓颉运行时库：

```text
libstdx.net.http.so                     libstdx.net.tls.so
libstdx.crypto.crypto.so                libstdx.crypto.digest.so
libstdx.crypto.x509.so                  libstdx.encoding.base64.so
libstdx.encoding.hex.so                 libstdx.encoding.json.so
libstdx.encoding.json.stream.so         libstdx.encoding.url.so
libstdx.log.so                          libstdx.logger.so
libstdx.serialization.serialization.so
libcangjie-runtime.so                   libboundscheck.so
```

两个值得注意的点：

1. **13 个 stdx 动态库必须随产物分发**，或在目标机配置 `LD_LIBRARY_PATH`。
2. **即使完全没用 HTTPS，`libstdx.net.tls.so` 和 `libstdx.crypto.x509.so` 也是硬依赖**——`stdx.net.http` 自己链了它们。「我不用 TLS 所以不需要这些库」是错的，精简镜像时删掉就起不来。

`cjpm run` 会自动处理路径，独立部署必须自己设：

```bash
export LD_LIBRARY_PATH=/opt/stdx/dynamic/stdx:$LD_LIBRARY_PATH
./main
```

## 静态链接也不等于免运行时

把 `path-option` 指向 `static/stdx` 并加 `compile-option = "-ldl"` 后：

```console
$ env -u LD_LIBRARY_PATH ldd target/release/bin/main | grep "not found"
    libcangjie-runtime.so => not found
    libboundscheck.so => not found
$ env -u LD_LIBRARY_PATH ./main
error while loading shared libraries: libcangjie-runtime.so: cannot open shared object file
```

**静态链接消掉了 13 个 stdx 库，但 `libcangjie-runtime.so` 和 `libboundscheck.so` 仍是动态依赖**，位于 `$CANGJIE_HOME/runtime/lib/linux_x86_64_cjnative/`。所谓「单文件部署」在仓颉这里不成立，镜像里必须带上这两个。

产物体积对比：动态 7.2 MB，静态 11.2 MB。

> **方法论：「静态链接」≠「目标机免运行时」。** 判断依据只能是 `ldd` + 干净环境实启动，不能是「我只用了标准库」这类推理。

## 容器化

```dockerfile
FROM ubuntu:22.04
RUN apt-get update && apt-get install -y libssl3 && rm -rf /var/lib/apt/lists/*
COPY runtime/lib/linux_x86_64_cjnative/libcangjie-runtime.so /opt/cj/
COPY runtime/lib/linux_x86_64_cjnative/libboundscheck.so     /opt/cj/
COPY stdx/dynamic/stdx/                                      /opt/stdx/
COPY target/release/bin/main                                 /app/main
ENV LD_LIBRARY_PATH=/opt/cj:/opt/stdx
ENV APP_HOST=0.0.0.0 APP_PORT=8080 APP_ENV=prod
EXPOSE 8080
CMD ["/app/main"]
```

清单：

- **`APP_HOST` 必须设 `0.0.0.0`**，默认的 `127.0.0.1` 在容器里外部访问不到。这是仅次于产物名的高频坑。
- OpenSSL 3 是 stdx crypto/net 的系统依赖，运行镜像里要装。
- 探针：liveness → `/healthz`，readiness → `/readyz`。二者的区别见[可观测性](./observability.md)。
- 日志直接写 stdout，由容器运行时采集；`APP_ENV != dev` 时自动是 JSON 格式。
- 滚动更新还需要配 `preStop`，原因见[生命周期与下线](./lifecycle-and-shutdown.md)。

## 交付前检查清单

```bash
cjpm build
env -u LD_LIBRARY_PATH ldd target/release/bin/main | grep "not found"   # 列出真实缺口
LD_LIBRARY_PATH=<预期的部署路径> ./target/release/bin/main               # 干净环境实启动
curl -fsS localhost:8080/healthz && curl -fsS localhost:8080/readyz     # 探针可达
```

三步全过才可以说「可部署」。只做过 `cjpm run` 不算——它替你设了库路径，掩盖了真实依赖。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| Dockerfile 里 `CMD ["/app/cjweb"]` | 容器起不来，报 no such file |
| 假设单文件可分发 | 目标机缺 `libcangjie-runtime.so` |
| 精简镜像时删掉 tls/x509 库 | 完全不用 HTTPS 也起不来 |
| 镜像里漏装 OpenSSL 3 | 运行期加载失败 |
| 监听 `127.0.0.1` | 容器外无法访问，排查方向容易跑偏到网络策略 |
| 只用 `cjpm run` 验证 | 真实运行时依赖从未被检验 |
