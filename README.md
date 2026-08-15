# DeepSeek Harness macOS Wrapper

一个为了方便启动 DeepSeek Harness 而制作的非官方 macOS 辅助工具。它只负责启动
本机 [`@deepseek-ai/dsh`](https://www.npmjs.com/package/@deepseek-ai/dsh) Web
服务、等待服务就绪、在独立 WebView 窗口中打开页面，以及管理端口和服务进程。

本项目不修改上游源码，也不复刻或重新实现 DeepSeek Harness；窗口中运行的功能
和界面仍由上游 DeepSeek Harness 提供。本项目的代码仅是一层本地启动与桌面窗口
封装。

> 本项目与 DeepSeek 官方无隶属或背书关系。DeepSeek 及相关名称、标识归其
> 各自权利人所有。

## 功能

- 使用原生 Cocoa/WebKit 窗口，不依赖 Chrome PWA；
- 默认使用 `3080`，占用时自动选择空闲的本机端口；
- 服务仅绑定并访问 `127.0.0.1`；
- `strict` 模式下，最后一个客户端断开约 10 秒后服务自动退出；
- `persist` 模式下，服务保持运行，可通过 `DSH Stop.app` 停止；
- App 与停止工具均包含 Intel 和 Apple Silicon 通用二进制。

## 系统要求

- macOS 12 或更高版本；
- Node.js 和 npm/npx；
- 系统命令：`bash`、`curl`、`lsof`；
- 从源码构建时需要 Xcode Command Line Tools。

首次使用 npx 启动时需要联网下载固定版本
`@deepseek-ai/dsh@0.1.0-rc.6`。也可以预先将 `dsh` 安装到 `PATH`。

## 使用方法

1. 下载或克隆整个仓库，不要单独移动 `.app`；
2. 双击 `DeepSeek Harness.app`；
3. macOS 首次拦截未公证应用时，在“系统设置 → 隐私与安全性”中确认打开；
4. 关闭最后一个窗口后，默认约 10 秒自动停止服务。

运行模式保存在 `~/.dsh/dsh-app.mode`：

```bash
echo strict > ~/.dsh/dsh-app.mode   # 默认：关窗即停
echo persist > ~/.dsh/dsh-app.mode  # 服务常驻，使用 DSH Stop 停止
```

需要固定端口或覆盖 DSH 包版本时：

```bash
DSH_PORT=8080 ./dsh-app.sh
DSH_PACKAGE=@deepseek-ai/dsh@0.1.0-rc.6 ./dsh-app.sh
```

主要运行状态和日志位于 `~/.dsh/`：

- `dsh-web.log`：服务日志；
- `dsh-web.pid`：本项目启动的服务进程；
- `dsh-web.port`：实际监听端口；
- `dsh-app.mode`：运行模式。

删除该目录可清理本项目的本地运行状态，但请先停止服务。

## 从源码构建

运行一键构建脚本：

```bash
./scripts/build.sh
```

该脚本会同步 App 内资源、编译两个通用二进制、清除会干扰签名验证的扩展属性，
并对两个 App 进行临时签名。临时签名适合本地使用和源码分发；正式发布安装包时，
应使用自己的 Apple Developer ID 完成签名与公证。

## 检查与测试

执行静态检查、编译、资源一致性和签名验证：

```bash
./scripts/check.sh
```

额外启动一个仅监听回环地址的临时测试服务，验证启动和停止流程：

```bash
./scripts/check.sh --integration
```

GitHub Actions 会在 macOS 环境中运行构建及完整检查。

## 隐私与安全

本封装自身不收集或上传遥测数据，只在本机启动服务、写入 `~/.dsh/` 状态和日志，
并在 WebView 中访问回环地址。`@deepseek-ai/dsh` 及其调用的模型、插件或第三方服务
可能有独立的数据处理行为；使用前请查看相应项目的配置与隐私条款。

请勿将 `.env`、访问令牌或包含敏感内容的日志提交到仓库；这些常见文件已列入
`.gitignore`，但提交前仍应检查暂存内容。

## 项目结构

- `native-app.m`：原生 WebView App 入口；
- `dsh-app.sh`：服务启动、端口选择和状态管理；
- `dsh-idle-exit.mjs`：无客户端时自动退出插件；
- `stop.c` / `dsh-stop.sh`：停止工具；
- `scripts/build.sh`：可复现构建入口；
- `scripts/check.sh`：发布前检查入口；
- `tests/fake-dsh.sh`：本地集成测试替身。

## 许可证

本项目自行编写的启动器代码使用 [MIT License](LICENSE)。DeepSeek Harness、上游
项目材料及品牌标识不因本项目的许可证而被重新授权，仍适用其各自许可证和条款。
具体归属和上游 MIT 声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
