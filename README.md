# koishi-oneclick

> Koishi 从零一键安装脚本：**一条命令装完 Docker、Koishi、数据库、可选容器和聊天平台**。
> 全程中文交互，插件和配置项都带注释说明“这是干什么的、装完去哪里配”。

仓库地址：<https://github.com/seven-XINZ/koishi-oneclick>

---

## 它解决什么问题

自己从零搭 Koishi，通常会卡在这些地方：

- 服务器上没装 Docker / Compose；
- 不知道 `koishi.yml` 怎么写，插件 key 和包名对不上；
- 插件装了一堆，但不知道每个是干嘛的；
- 接了 QQ 还要另装 NapCat，端口和 Token 对不上；
- 数据库、反向代理、HTTPS 一步步配，错一步就起不来。

这个脚本把上面这些串成一条交互流程：**选平台 → 选数据库 → 选容器 → 选插件 → 逐个填配置 → 自动生成项目 → 自动构建并启动**。装完打开浏览器就是 Koishi 控制台。

---

## 30 秒开始

支持 **Linux x86_64 / arm64、WSL2**，需要能访问外网。Windows 请先在 WSL2 里跑。

### 方式 A：一条命令（推荐）

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/seven-XINZ/koishi-oneclick/main/install.sh)"
```

> 不要用 `curl ... | bash`。脚本要读 `/dev/tty` 做交互，管道方式会抢走标准输入。

### 方式 B：克隆后运行

```bash
git clone https://github.com/seven-XINZ/koishi-oneclick.git
cd koishi-oneclick
bash install.sh
```

### 先干跑看看会生成什么

不装 Docker、不启动容器，只在临时目录生成配置：

```bash
bash install.sh --dry-run --demo --dir /tmp/koishi-demo
ls /tmp/koishi-demo
```

`--demo` 会填演示用的 Token 和密码，**只适合本地看结构，不要拿去上线**。

---

## 安装流程

脚本按顺序走 8 步，每一步都有中文说明：

1. **环境检查**：检测 Linux/WSL2、CPU 架构、curl；没有 Docker 时自动调用官方脚本安装 Docker 和 Compose。
2. **安装位置**：安装目录（默认 `~/koishi`）、控制台端口（默认 `5140`）、时区（默认 `Asia/Shanghai`）。端口被占用会提示。
3. **数据库**：SQLite（零容器，推荐先用）、PostgreSQL 容器、外部 PostgreSQL、外部 MySQL/MariaDB。
4. **可选容器**：PostgreSQL、Redis、NapCat（QQ 协议端）、Caddy（自动 HTTPS）。脚本会自动处理 `depends_on` 和健康检查。
5. **插件包**：基础层默认全装；再按“群管 / AI / 内容 / 游戏 / 工具”分组勾选。每个插件都有用途注释。
6. **逐插件配置**：选中的插件会逐个询问关键参数，并打印“装完去哪里操作”的提示。
7. **聊天平台**：QQ（NapCat/OneBot）、QQ 官方机器人、Telegram、Discord、KOOK、飞书/Lark、Satori，可多选。
8. **自动装机**：生成 `koishi.yml`、`docker-compose.yml`、`Dockerfile`、`package.json`、`.env`、`Caddyfile`，执行 `docker compose up -d --build`，等待健康检查通过后打印访问地址。

装完后：

```text
http://服务器IP:5140/        # Koishi 控制台
```

首次进入按页面提示初始化管理员账号。

---

## 生成的目录

```text
~/koishi/
├── koishi.yml            # 机器人配置（含 Token，权限 600）
├── docker-compose.yml    # 服务编排
├── Dockerfile            # Koishi 镜像
├── package.json          # 插件依赖
├── .env                  # 端口/密码/Token（权限 600）
├── Caddyfile             # 选了 Caddy 才有
├── data/
│   ├── assets/           # 图片、语音等资源
│   ├── koishi.db         # SQLite 模式
│   ├── postgres/         # PostgreSQL 容器数据
│   ├── redis/            # Redis 数据
│   └── napcat/           # NapCat 配置和 QQ 登录态
└── backups/              # 重复安装时的旧配置备份
```

**迁移或备份，直接打包整个 `~/koishi` 目录即可。** 但 `.env` 和 `koishi.yml` 含密码/Token，别传到公开仓库。

---

## 选配一览

| 类别 | 可选内容 | 说明 |
| --- | --- | --- |
| 数据库 | SQLite / PostgreSQL 容器 / 外部 PostgreSQL / 外部 MySQL | 小群先用 SQLite；多平台、多人长期用 PostgreSQL |
| 容器 | PostgreSQL、Redis、NapCat、Caddy | 不选也能跑；NapCat 是 QQ 协议端，Caddy 负责 HTTPS |
| 平台 | OneBot、QQ 官方、Telegram、Discord、KOOK、飞书、Satori | 可多选；每个平台的注册/登录步骤见 [平台接入](docs/PLATFORMS.md) |
| 插件 | 基础 14 个 + 数据库 3 + 平台 7 + 群管 8 + AI 9 + 内容 8 + 游戏 8 + 工具 9 | 基础层默认全装；插件清单见 [插件说明](docs/PLUGINS.md) |

插件包名和版本在生成前会做基础校验；装完仍可在控制台「插件市场」里搜索、安装、升级社区插件。

---

## 平台接入速查

| 平台 | 需要准备 | 脚本里填什么 | 详细说明 |
| --- | --- | --- | --- |
| QQ（NapCat / OneBot） | 一个 QQ 小号、NapCat 容器 | 机器人 QQ 号、`ws://napcat:3001`、Token | [PLATFORMS.md#qq-napcat](docs/PLATFORMS.md#qq--napcat-onebot) |
| QQ 官方机器人 | [QQ 开放平台](https://q.qq.com/) 应用 | `id`、`key`、`token`、沙箱开关 | [PLATFORMS.md#qq-官方](docs/PLATFORMS.md#qq-官方机器人) |
| Telegram | [@BotFather](https://t.me/BotFather) | Bot Token | [PLATFORMS.md#telegram](docs/PLATFORMS.md#telegram) |
| Discord | [开发者后台](https://discord.com/developers/applications) | Bot Token | [PLATFORMS.md#discord](docs/PLATFORMS.md#discord) |
| KOOK | [开发者平台](https://developer.kookapp.cn/) | Bot Token | [PLATFORMS.md#kook](docs/PLATFORMS.md#kook) |
| 飞书 / Lark | [开放平台](https://open.feishu.cn/) 自建应用 | App ID、App Secret、回调地址 | [PLATFORMS.md#飞书--lark](docs/PLATFORMS.md#飞书--lark) |
| Satori | 已有 Satori 服务端 | WebSocket 地址、Token | [PLATFORMS.md#satori](docs/PLATFORMS.md#satori) |

**一个平台都不选也能装**：Koishi 会带控制台沙盒，先在网页里测试指令，之后再接平台。

---

## 常用命令

```bash
cd ~/koishi

docker compose ps                 # 看状态
docker compose logs -f koishi     # 看 Koishi 日志
docker compose logs -f napcat     # 看 NapCat 日志
docker compose restart koishi     # 改完配置重启
docker compose up -d --build      # 改插件后重建
docker compose down               # 停止（数据保留）
```

NapCat 的 WebUI 只绑定 `127.0.0.1:6099`，远程服务器用 SSH 隧道访问：

```bash
ssh -L 6099:127.0.0.1:6099 用户名@服务器
# 然后浏览器打开脚本打印的带 token 的 URL
```

---

## 升级、备份、卸载

**备份**

```bash
tar czf koishi-backup-$(date +%F).tar.gz -C ~ koishi
```

**升级 Koishi / 插件**

```bash
cd ~/koishi
# 改 package.json 里的版本，或在控制台插件市场里升级
docker compose up -d --build
```

**重装**

重新运行 `install.sh`，脚本会把旧配置备份到 `backups/`，`data/` 不动。

**卸载**

```bash
cd ~/koishi
docker compose down
# 确认不再需要数据后，再删目录
# rm -rf ~/koishi
```

---

## 安全须知

- `.env`、`koishi.yml` 默认权限 `600`，并且 `.gitignore` 已排除；不要提交到公开仓库。
- 控制台默认绑定 `0.0.0.0`。公网服务器建议只开 80/443，用 Caddy 反代，或者把 `KOISHI_BIND` 改成 `127.0.0.1`。
- NapCat WebUI 只绑定本机，必须走 SSH 隧道；不要把 `6099` 暴露到公网。
- 协议端有账号风控风险，QQ 建议用不重要的号；不要拿主号试。
- 生产环境请设置防火墙、强密码、定期备份；Token 泄露后立即在对应平台重置。

更多见 [安全说明](docs/SECURITY.md)。

---

## 已验证范围

本仓库在提交前做了这些静态验证：

- `bash -n install.sh` 语法检查通过；
- `install.sh --dry-run --demo` 能生成完整项目，`koishi.yml` 可被 YAML 解析；
- `docker compose config`（Compose v5.8.1）校验通过，健康检查变量能正确展开；
- 演示配置里的 39 个插件依赖可用 `npm install --package-lock-only` 解析。

**没有在本机实际 `docker compose build/up`**（开发环境没有 Docker）。首次在真实服务器构建时，npm 原生模块、Chromium 下载可能受网络影响；遇到问题先看 [排障手册](docs/TROUBLESHOOTING.md)。

---

## 文档

- [插件说明](docs/PLUGINS.md)：66 个插件的用途、包名、配置提示
- [平台接入](docs/PLATFORMS.md)：各平台注册、登录、回调、权限
- [容器说明](docs/CONTAINERS.md)：PostgreSQL / Redis / NapCat / Caddy 的端口、数据、备份
- [排障手册](docs/TROUBLESHOOTING.md)：构建失败、端口占用、扫码、证书、数据库连接
- [安全说明](docs/SECURITY.md)：密钥、公网暴露、权限、备份

---

## License

MIT © 2026 seven-XINZ
