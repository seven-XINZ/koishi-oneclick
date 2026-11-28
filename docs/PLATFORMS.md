# 平台接入说明

脚本支持 7 种接入方式，**可以多选，也可以一个都不选**。不选平台时，Koishi 仍会带控制台沙盒，可以在网页里先测试指令。

> 所有 Token / Secret 都建议只填在脚本或控制台里，不要写进公开仓库、截图或聊天记录。

---

## 通用流程

1. 在对应平台注册开发者账号或创建 Bot；
2. 拿到 Token / AppID / Secret；
3. 运行 `install.sh`，在“聊天平台”这一步勾选平台并填凭证；
4. 装完后在 Koishi 控制台「插件配置」里确认适配器已启用；
5. 把机器人拉进群/频道，发一条 `help` 测试；
6. 不回复时先看 `docker compose logs -f koishi`，再看对应平台的说明。

---

## QQ / NapCat (OneBot)

这是最常见的 QQ 接入方式：**NapCat 负责登录 QQ，Koishi 通过 OneBot 11 协议连接 NapCat**。

### 需要准备

- 一个 QQ 号。**强烈建议用不常用的小号**，协议端有风控风险。
- 服务器能拉取 `mlikiowa/napcat-docker:latest` 镜像。
- 手机 QQ 能扫码（首次登录需要）。

### 注册 / 登录

1. 脚本在“可选容器”里勾选 **NapCat**，会自动生成 `napcat` 服务，并把 WebUI 绑定到 `127.0.0.1:6099`。
2. 装完后在服务器上建 SSH 隧道：

   ```bash
   ssh -L 6099:127.0.0.1:6099 用户名@服务器
   ```

3. 浏览器打开脚本打印的地址，格式类似：

   ```text
   http://127.0.0.1:6099/webui?token=你的NAPCAT_WEBUI_TOKEN
   ```

   Token 在 `~/koishi/.env` 的 `NAPCAT_WEBUI_TOKEN` 里。
4. 在 WebUI 里用手机 QQ 扫码登录。登录成功后 WebUI 会显示账号信息。
5. 如果二维码不显示，看日志：

   ```bash
   cd ~/koishi
   docker compose logs -n 100 napcat
   ```

### 对接 Koishi

脚本默认使用 **正向 WebSocket**：

| 配置项 | 值 | 说明 |
| --- | --- | --- |
| `protocol` | `ws` | 固定 |
| `selfId` | 机器人 QQ 号 | 必须是字符串 |
| `endpoint` | `ws://napcat:3001` | Compose 网络内的服务名 |
| `token` | 空或 NapCat 里设置的 Token | 两边要一致 |

NapCat 侧确认：

- 网络配置里启用了 WebSocket 服务，端口 `3001`；
- 如果设置了 Token，Koishi 的 `token` 要填同一个；
- 不要把自己的 `3001` 暴露到公网。

### 拉群测试

- 用机器人 QQ 号加群，或让群管拉进去；
- 给机器人管理员权限，群管类插件才能禁言/踢人；
- 群里发 `help`，或在控制台沙盒里发指令测试。

### 常见问题

- **扫码后马上掉线**：QQ 风控，换小号、换网络、降低操作频率。
- **Koishi 连不上 NapCat**：确认两个容器在同一 Compose 网络；`endpoint` 用服务名 `napcat`，不要写 `127.0.0.1`。
- **群里不回复**：检查 `selfId` 是否是机器人 QQ 号；检查 NapCat 是否在线；看 Koishi 日志有没有连接成功。

---

## QQ 官方机器人

适合有企业/主体资质、需要官方 API 的场景。个人开发者也可以先申请沙箱测试。

### 注册

1. 打开 [QQ 开放平台](https://q.qq.com/)，注册开发者；
2. 创建机器人应用，填写名称、头像、描述；
3. 在「开发设置」里拿到：
   - `AppID`（脚本里的 `id`）
   - `AppSecret`（脚本里的 `key`）
   - `Token`（脚本里的 `token`）
4. 在沙箱配置里添加测试群，把机器人拉进沙箱群。

### 脚本里填什么

```yaml
adapter-qq:
  id: "你的 AppID"
  key: "你的 AppSecret"
  token: "你的 Token"
  type: private      # 私域机器人；公域改 public
  sandbox: true      # 审核通过前保持 true
```

### 注意

- 官方机器人只能收到 @ 它的消息，或频道里特定事件；
- 沙箱环境只有沙箱群能用，上线前把 `sandbox` 改 `false`；
- 需要配置 IP 白名单/回调的，按 QQ 开放平台当前要求操作；
- 官方 API 有频率限制，别拿它做高频刷屏。

---

## Telegram

### 注册 Bot

1. 在 Telegram 里搜索 [@BotFather](https://t.me/BotFather)，发送 `/newbot`；
2. 按提示设置显示名和用户名（用户名必须以 `bot` 结尾）；
3. 拿到 HTTP API Token，形如 `123456:ABC...`。

### 群聊设置

1. 把 Bot 拉进群；
2. 给 Bot 管理员权限（至少能发消息、删消息）；
3. 默认 privacy mode 下 Bot 只能收到 `/命令` 和 @ 它的消息。要让它读所有群消息：
   - 对 @BotFather 发 `/setprivacy`；
   - 选择你的 Bot；
   - 设为 `Disable`；
   - **把 Bot 移出群再重新拉进去**，设置才生效。

### 脚本里填什么

```yaml
adapter-telegram:
  token: "123456:ABC..."
```

### 测试

- 私聊 Bot 发 `/help`；
- 群里 @Bot 发 `help`；
- 不回复时看日志里有没有 `409 Conflict`：同一个 Token 只能有一个进程在轮询，关掉其它实例。

---

## Discord

### 注册 Bot

1. 打开 [Discord 开发者后台](https://discord.com/developers/applications)；
2. `New Application` → 填名字；
3. 左侧 `Bot` → `Add Bot`；
4. `Reset Token` 拿到 Bot Token（只显示一次，马上保存）；
5. 打开 **MESSAGE CONTENT INTENT**（读消息内容必须）；
6. 需要成员事件的话再开 **SERVER MEMBERS INTENT**。

### 邀请 Bot

1. 左侧 `OAuth2` → `URL Generator`；
2. Scopes 勾 `bot` 和 `applications.commands`；
3. Bot Permissions 至少勾：
   - View Channels
   - Send Messages
   - Read Message History
   - Embed Links
   - Manage Messages（要撤回/管理时）
4. 复制生成的 URL，在浏览器打开，选择服务器授权。

### 脚本里填什么

```yaml
adapter-discord:
  token: "你的 Bot Token"
```

### 测试

- 频道里 @Bot 发 `help`；
- 不回复先确认 MESSAGE CONTENT INTENT 已开，改完要重启 Koishi；
- Bot 在线但看不到消息，通常是 Intent 或频道权限问题。

---

## KOOK

KOOK 原名开黑啦，适合游戏/社区群。

### 注册

1. 打开 [KOOK 开发者平台](https://developer.kookapp.cn/)；
2. 创建应用；
3. 在应用详情里拿到 **Bot Token**；
4. 用「机器人邀请链接」把 Bot 拉进服务器；
5. 给 Bot 管理员或相应频道权限。

### 脚本里填什么

```yaml
adapter-kook:
  token: "你的 Bot Token"
```

### 测试

- 频道里 @Bot 发 `help`；
- KOOK 的消息卡片格式和 QQ 不同，图片类插件可能需要额外配置；
- 不回复时确认 Bot 已加入服务器，且有频道可见/发言权限。

---

## 飞书 / Lark

飞书适配器需要 **公网 HTTPS 回调**，所以建议同时勾选 Caddy，并准备一个已解析到服务器的域名。

### 注册

1. 打开 [飞书开放平台](https://open.feishu.cn/)（国际版是 [Lark](https://open.larksuite.com/)）；
2. 创建「企业自建应用」；
3. 在「凭证与基础信息」里拿到：
   - `App ID`
   - `App Secret`
4. 在「添加应用能力」里启用 **机器人**；
5. 在「权限管理」里开通：
   - 获取与发送单聊、群组消息
   - 以应用身份发消息
   - 读取群信息（群管类插件需要）
6. 在「事件订阅」里添加：
   - `im.message.receive_v1`（接收消息）
   - 需要进群/出群事件时再加 `im.chat.member.bot.added_v1` 等
7. 在「事件订阅」的请求地址填：

   ```text
   https://你的域名/feishu
   ```

8. 如果开启了加密，把 `Encrypt Key` 和 `Verification Token` 也填到脚本里；
9. 创建版本并发布，等管理员审核通过；
10. 在飞书里把机器人加到群，@它测试。

### 脚本里填什么

```yaml
adapter-lark:
  appId: "cli_xxx"
  appSecret: "xxx"
  encryptKey: "xxx"            # 没开加密可空
  verificationToken: "xxx"     # 没开可空
  path: "/feishu"
  selfUrl: "https://bot.example.com"
```

### Caddy 配置

脚本选 Caddy 后会生成 `Caddyfile`，把域名反代到 `koishi:5140`。需要：

- 域名 A/AAAA 记录已指向服务器；
- 服务器放行 80/443；
- 邮箱填给 Let's Encrypt 的 ACME 账号；
- 首次签发证书需要几十秒，失败看 `docker compose logs -f caddy`。

### 常见问题

- **回调 URL 校验失败**：确认 `https://域名/feishu` 公网可访问，证书有效，路径一致；
- **机器人收不到消息**：事件订阅没加 `im.message.receive_v1`，或应用版本没发布；
- **能收不能发**：权限里少了“以应用身份发消息”；
- **群聊 @ 才回复**：飞书群默认需要 @ 机器人，按平台设置调整。

---

## Satori

Satori 是一个跨平台协议层。适合你已经有 Satori 服务端（例如别的框架提供）的情况。

### 准备

- 一个正在运行的 Satori 服务端；
- 它的 WebSocket 地址；
- 如果服务端开了鉴权，准备 Token。

### 脚本里填什么

```yaml
adapter-satori:
  endpoint: "ws://127.0.0.1:5500/satori"
  token: "你的 Token"
```

### 注意

- Satori 不是聊天平台本身，它背后还要接 QQ/Telegram 等实现；
- 地址要能从 Koishi 容器访问：同机用 `host.docker.internal` 或 Docker 网络服务名，不要写容器内的 `127.0.0.1`；
- 新手建议直接用 OneBot/NapCat 或官方适配器。

---

## 端口与暴露面

| 服务 | 默认端口 | 绑定 | 是否建议公网 |
| --- | --- | --- | --- |
| Koishi 控制台 | `5140` | `0.0.0.0` | 建议只开 80/443 反代，或改 `127.0.0.1` |
| NapCat WebUI | `6099` | `127.0.0.1` | 否，只走 SSH 隧道 |
| NapCat OneBot WS | `3001` | `127.0.0.1` | 否，只给 Koishi 容器 |
| Caddy | `80` / `443` | `0.0.0.0` | 是 |

---

## 平台选择建议

- **只想快速跑通 QQ 群**：NapCat + OneBot，成本最低。
- **有企业资质、要官方通道**：QQ 官方机器人。
- **海外社区**：Telegram / Discord。
- **游戏社群**：KOOK。
- **公司/团队内部**：飞书，配合 Caddy。
- **已有 Satori 生态**：Satori 适配器。

更多排障见 [TROUBLESHOOTING.md](TROUBLESHOOTING.md)。
