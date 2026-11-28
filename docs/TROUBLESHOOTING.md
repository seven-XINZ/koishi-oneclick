# 排障手册

先做三件事：

```bash
cd ~/koishi
docker compose ps
docker compose logs --tail=100 koishi
docker compose logs --tail=100 napcat
```

90% 的问题能在日志里看到原因。

---

## 安装后自动校验失败

脚本装完会自动校验：文件是否生成、每个已选插件是否有配置、依赖是否写入、Compose 是否能解析、容器是否运行/健康、控制台 HTTP 是否响应、平台凭证和数据库密码是否为空。

- **交互模式**：会进入逐项修复，一次只处理一个失败项，重新询问该项；改完自动重写配置、重启容器并重新校验。多个失败项按顺序处理，最多 3 轮。
- **非交互模式**（`--non-interactive`）：不弹问，直接以退出码 `1` 结束，适合 CI。
- 容器类失败会先尝试 `docker compose up -d` 和重启；还不行就看对应容器日志。
- 凭证类失败会重新询问；如果某项没有交互配置（例如 `koishi.yml` 生成失败），脚本会提示你重跑或看日志。

---

## 安装阶段

### 普通用户运行被拒绝

脚本要求 root，非 root 会立即退出并打印提权方法。按提示进入 root：

```bash
sudo -i
bash install.sh
```

RHEL / CentOS 系也可以 `su -`。不建议只写 `sudo bash install.sh`，因为后面 `docker`、安装目录、日志命令容易混用用户环境。

root 下安装目录默认是 `/root/koishi`，运行后仍会提示你输入目标目录。

### 没有 `/dev/tty`

说明你是用 `curl | bash` 或把脚本喂给了管道。改成：

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/seven-XINZ/koishi-oneclick/main/install.sh)"
```

或者先下载再运行：

```bash
curl -fsSLO https://raw.githubusercontent.com/seven-XINZ/koishi-oneclick/main/install.sh
bash install.sh
```

### Docker 安装失败

看脚本输出里的 apt/dnf 报错。常见原因：

- 系统太老，Docker 官方脚本不支持；
- 服务器 DNS 不通，拉不到镜像；
- 公司网络需要代理。

手动装 Docker 后重跑脚本即可，脚本会检测到已安装。

### 端口被占用

```bash
ss -ltnp | grep 5140
```

换端口：

```bash
bash install.sh --port 5141
```

或者停掉占用端口的服务。

---

## 构建阶段

### `npm install` 很慢 / 卡住

Dockerfile 默认用 `https://registry.npmmirror.com`。海外服务器可以改成官方源：

```bash
# 重新生成时改 Dockerfile 里的 ARG
NPM_REGISTRY=https://registry.npmjs.org
```

或者构建时传参：

```bash
docker compose build --build-arg NPM_REGISTRY=https://registry.npmjs.org
```

### 原生模块编译失败

`canvas`、`sqlite3` 等可能需要编译工具。脚本的 Dockerfile 已经装了 `python3 make g++` 和 Cairo/Pango 依赖。仍然失败时：

- 看完整报错里的模块名；
- 换 `node:22-bookworm`（非 slim）再试；
- 或者先取消 `canvas`，用纯 JS 插件。

### Chromium 下载失败

选了 `puppeteer` 时镜像会装 `chromium` 和字体。国内网络可能慢，多等几分钟。构建失败可以：

- 先取消 Puppeteer，装完后再在控制台装；
- 或给 Docker 配镜像加速。

### 磁盘不够

```bash
df -h
docker system df
```

清理无用镜像/构建缓存：

```bash
docker system prune -af
```

注意别误删正在用的数据卷。

---

## 启动阶段

### Koishi 容器一直重启

```bash
docker compose logs --tail=200 koishi
```

常见原因：

- `koishi.yml` 缩进/语法错；
- 插件包没装上；
- 数据库连不上；
- 端口被占。

先临时把 `koishi.yml` 备份，换最小配置启动，确认是哪个插件导致。

### 控制台打不开

1. `docker compose ps` 看 `koishi` 是否 `Up`；
2. 宿主机 `curl -I http://127.0.0.1:5140`；
3. 云服务器安全组是否放行 5140；
4. 如果用了 Caddy，访问 `https://域名`，不要访问 5140；
5. 看 `docker compose logs koishi` 有没有 `listen EADDRINUSE`。

### 健康检查失败

```bash
docker inspect --format '{{json .State.Health}}' koishi
```

Koishi 的健康检查是请求 `http://127.0.0.1:5140`。控制台没起来就会失败。先看日志，不要只重启。

---

## 数据库

### PostgreSQL `password authentication failed`

`.env` 改了密码，但 `data/postgres` 里还是初始化时的旧密码。解决：

- 把 `.env` 改回旧密码；或
- 备份数据后删 `data/postgres` 重新初始化（会丢数据）；或
- 进容器改密码：

```bash
docker compose exec postgres psql -U koishi -d koishi -c "ALTER USER koishi WITH PASSWORD '新密码';"
```

### `database "koishi" does not exist`

旧数据卷不会自动建新库。进容器：

```bash
docker compose exec postgres psql -U koishi -d postgres -c "CREATE DATABASE koishi;"
```

### SQLite `database is locked`

- 确认只有一个 Koishi 实例在用同一个 `koishi.db`；
- 不要同时挂载到两个容器；
- 大群/多平台建议换 PostgreSQL。

### MySQL 连接失败

- 库要先建好；
- 用户要有读写权限；
- 云数据库要放行 Koishi 服务器 IP；
- MySQL 8 的认证插件可能需要 `mysql_native_password`。

---

## QQ / NapCat

### 二维码不显示

```bash
docker compose logs -n 200 napcat
```

NapCat 首次启动会打印二维码链接/文件。WebUI 打不开时确认 SSH 隧道是否建好，Token 是否带在 URL 里。

### 扫码后掉线

- QQ 风控，换小号/换网络；
- 不要在短时间内反复扫码；
- 检查服务器时间是否准确（`date`）；
- 看 NapCat 日志里的错误码。

### Koishi 连不上 NapCat

```bash
docker compose exec koishi sh -c 'wget -qO- http://napcat:3001 || true'
```

- 确认 `endpoint` 是 `ws://napcat:3001`；
- 确认 NapCat 的 WebSocket 服务已开启；
- 确认两个容器在同一个 Compose 项目网络；
- Token 两边一致。

### 群里 @ 了但不回复

- `selfId` 是否机器人 QQ 号；
- 机器人是否在群里；
- 是否被禁言/限制；
- 看 Koishi 日志有没有收到消息事件；
- 群管插件需要机器人是管理员。

### NapCat 端口不要暴露

`6099` 和 `3001` 只绑定 `127.0.0.1`。如果改了 compose 映射到 `0.0.0.0`，等于把 QQ 控制权交给公网。

---

## Telegram / Discord / KOOK

### Telegram `409 Conflict`

同一个 Bot Token 有多个实例在轮询。关掉其它 Koishi/脚本实例，只留一个。

### Telegram 群里不回复

- 默认 privacy mode 只收命令和 @；
- 对 BotFather `/setprivacy` 设为 Disable；
- 把 Bot 移出群再拉回来；
- 给 Bot 发消息权限。

### Discord 收不到消息

- 开发者后台开启 **MESSAGE CONTENT INTENT**；
- 改完重启 Koishi；
- 检查频道权限：View Channels / Send Messages / Read Message History；
- Bot 是否被禁言/角色权限不足。

### KOOK 不回复

- Bot 是否已加入服务器；
- 频道是否允许 Bot 发言；
- Token 是否是 Bot Token，不是应用 Token；
- 看 Koishi 日志里的 401/403。

---

## 飞书 / Lark

### 回调校验失败

- `https://域名/feishu` 必须公网可访问；
- 证书必须有效，不能自签；
- 路径要和 `adapter-lark` 的 `path` 一致；
- Caddy 是否正常反代到 `koishi:5140`；
- 事件订阅里的 Encrypt Key / Verification Token 要和脚本一致。

### 能收消息不能发

- 权限里开通“以应用身份发消息”；
- 应用版本要发布并通过审核；
- 机器人要被加进群；
- 群里可能需要 @ 机器人才触发。

### 事件订阅没有 `im.message.receive_v1`

去开放平台「事件订阅」添加，保存后再发布版本。

---

## Caddy / HTTPS

### 证书签发失败

```bash
docker compose logs -f caddy
```

- 域名 DNS 是否指向这台服务器；
- 80/443 是否被占用；
- 安全组是否放行；
- 域名是否已备案/被拦截（国内服务器注意）；
- 邮箱是否有效。

### 80/443 被其它服务占用

```bash
ss -ltnp | grep -E ':80|:443'
```

停掉 Nginx/Apache/宝塔，或改用其它反代。

---

## 插件相关

### 插件装了但没反应

- 控制台「插件配置」里是否启用；
- 是否缺依赖插件（如 Puppeteer/数据库）；
- 看日志里的插件名和报错；
- 群里发 `help` 看指令是否注册。

### 两个插件抢同一个指令

只保留一个。比如两个签到、两个经济、两个关键词回复，容易冲突。

### 图片/卡片发不出来

- 先测 `puppeteer` 截图；
- 缺字体就装 `fonts-noto-cjk`；
- 群平台限制图片尺寸/格式；
- 看日志里的 Chromium 报错。

---

## 性能

### 内存占用高

- Chromium 最吃内存，不用就取消 Puppeteer；
- 限制 Chromium 并发；
- 大群换 PostgreSQL，别用 SQLite；
- `docker stats` 看谁在吃。

### 日志太大

```bash
du -sh ~/koishi/data/*
```

控制台日志级别调到 `info`，别长期开 `debug`。Docker 日志可以限制：

```yaml
logging:
  driver: json-file
  options:
    max-size: "10m"
    max-file: "3"
```

---

## 还是起不来

收集这些信息再求助：

```bash
cd ~/koishi
docker compose ps > debug.txt
docker compose logs --tail=200 koishi >> debug.txt
docker compose logs --tail=200 napcat >> debug.txt
docker version >> debug.txt
uname -a >> debug.txt
```

**发出去之前先把 Token、密码、QQ 号打码。**
