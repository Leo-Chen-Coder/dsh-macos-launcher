/**
 * dsh-idle-exit — 服务器内建"无客户端自动退出"插件（关窗即停）。
 *
 * 由 DeepSeek Harness 启动脚本通过 `--patch` 覆盖层注入 web profile：
 *  - 记录服务器收到的每条 TCP 连接（HTTP + WebSocket 升级都算）
 *  - 所有连接断开并持续满宽限期后，服务器自行退出（PWA 窗口全部关闭即触发）
 *  - 从未有过任何客户端连接时不会退出（防止 PWA 还没来得及打开就被误杀）
 *
 * 配置项（来自 patch 行 config）：
 *  - graceSeconds: 连接全断后等待的秒数（默认 10）
 *  - pollMs: 轮询间隔毫秒（默认 2000）
 *  - exitWhenNeverConnected: true 时"从未连接"也退出（测试用，默认 false）
 */
import { unlinkSync } from "node:fs";

export default {
  name: "idle-exit",
  inject: ["webServer", "timer"],
  apply(ctx, config = {}) {
    const graceMs = (config.graceSeconds ?? 10) * 1000;
    const pollMs = config.pollMs ?? 2000;
    const exitWhenNeverConnected = config.exitWhenNeverConnected === true;
    const stateDir = process.env.DSH_STATE_DIR ?? `${process.env.HOME}/.dsh`;
    const pidfile = process.env.DSH_PIDFILE ?? `${stateDir}/dsh-web.pid`;
    const portfile = process.env.DSH_PORTFILE ?? `${stateDir}/dsh-web.port`;

    const sockets = new Set();
    const server = ctx.webServer.server;
    server.on("connection", (socket) => {
      sockets.add(socket);
      socket.on("close", () => sockets.delete(socket));
      socket.on("error", () => sockets.delete(socket));
    });

    let seenClient = false;
    let idleSince = 0;

    ctx.setInterval(() => {
      if (sockets.size > 0) {
        seenClient = true;
        idleSince = 0;
        return;
      }
      if (!seenClient && !exitWhenNeverConnected) return;
      const now = Date.now();
      if (!idleSince) idleSince = now;
      if (now - idleSince >= graceMs) {
        console.log(`[idle-exit] 所有客户端已断开 ${graceMs / 1000}s，服务器退出`);
        for (const stateFile of [pidfile, portfile]) {
          try {
            unlinkSync(stateFile);
          } catch {
            /* 状态文件不存在或不可写时忽略 */
          }
        }
        process.exit(0);
      }
    }, pollMs);

    console.log(
      `[idle-exit] armed (grace=${graceMs / 1000}s poll=${pollMs}ms exitWhenNeverConnected=${exitWhenNeverConnected})`
    );
  },
};
