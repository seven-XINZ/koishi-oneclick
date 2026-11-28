# 容器说明

脚本生成的是标准 Docker Compose 项目。所有服务都在同一个 Compose 网络里，服务名可以直接当主机名用：

```text
koishi → postgres / redis / napcat
caddy → koishi:5140
```

---

## 服务一览

| 服务名 | 镜像 | 默认端口 | 什么时候需要 |
| --- | --- | --- | --- |
| `koishi` | 本地构建 `koishi-oneclick:local` | `5140` | 必选 |
| `postgres` | `postgres:16-alpine` | 内部 `5432` | 选 PostgreSQL 容器时 |
| `redis` | `redis:7-alpine` | 内部 `6379` | 选 Redis 时 |
| `napcat` | `mlikiowa/napcat-docker:latest` | `127.0.0.1:6099`、`127.0.0.1:3001` | 接 QQ OneBot 时 |
| `caddy` | `caddy:2-alpine` | `80`、`443` | 要自动 HTTPS 时 |

---

## PostgreSQL

### 什么时候用

- 多平台同时在线；
- 群多、用户多、消息量大；
- 需要长期保存签到、经济、长期记忆等数据；
- 以后想从 SQLite 迁移，直接换数据库更省事。

小群、单机、先试用，SQLite 就够。

### 脚本怎么生成

- 选“PostgreSQL 容器”时，自动加 `postgres` 服务；
- 自动生成 `POSTGRES_DB`、`POSTGRES_USER`、`POSTGRES_PASSWORD`；
- `koishi` 服务加 `depends_on: postgres: condition: service_healthy`；
- 数据落在 `~/koishi/data/postgres`；
- 健康检查用 `pg_isready`，变量由 Compose 展开，不会把字面 `$` 传给容器。

### 连接参数

Koishi 容器里连：

```yaml
host: postgres
port: 5432
username: koishi
password: 见 .env 的 POSTGRES_PASSWORD
database: koishi
```

宿主机上一般不需要暴露 5432。要用图形客户端远程连，临时加端口映射，用完删掉。

### 备份

```bash
cd ~/koishi
docker compose exec -T postgres pg_dump -U koishi koishi > backup-$(date +%F).sql
```

恢复：

```bash
cat backup-2026-11-29.sql | docker compose exec -T postgres psql -U koishi -d koishi
```

### 常见问题

- **password authentication failed**：`.env` 改了密码但数据卷里还是旧密码。要么改回旧密码，要么删 `data/postgres` 重新初始化（会丢数据）。
- **database does not exist**：`POSTGRES_DB` 改了，但旧数据卷不会自动建新库；进容器手动 `createdb`，或重建数据卷。
- **端口冲突**：容器方案不需要映射 5432 到宿主机；如果映射了，改宿主机端口。

---

## Redis

### 什么时候用

- 需要缓存的插件；
- 多进程/多实例共享状态；
- 某些插件明确要求 Redis。

Koishi 本体不强制 Redis。单机小群可以先不选。

### 脚本怎么生成

- 选 Redis 时加 `redis` 服务；
- `--appendonly yes` 持久化；
- `--requirepass` 用 `.env` 的 `REDIS_PASSWORD`；
- 数据落在 `~/koishi/data/redis`；
- 健康检查用 `redis-cli -a ... ping`。

### 连接参数

```yaml
host: redis
port: 6379
password: 见 .env 的 REDIS_PASSWORD
```

### 注意

- Redis 默认只在 Compose 网络内，不映射到宿主机；
- 不要把 6379 暴露到公网，Redis 未授权访问是常见入侵入口；
- 备份直接打包 `data/redis`，或 `redis-cli BGSAVE` 后拷贝 `dump.rdb`。

---

## NapCat

### 作用

NapCat 是一个 QQ 协议端，对外提供 OneBot 11 的 WebSocket 服务。Koishi 通过 `adapter-onebot` 连它。

### 脚本怎么生成

- 选 NapCat 时加 `napcat` 服务；
- `MODE: ws`，开启 WebSocket；
- WebUI 只绑定 `127.0.0.1:6099`；
- OneBot WS 只绑定 `127.0.0.1:3001`，Koishi 通过 Compose 网络访问 `ws://napcat:3001`；
- QQ 登录态落在 `~/koishi/data/napcat/qq`；
- 配置和插件落在 `data/napcat/config`、`data/napcat/plugins`。

### 首次登录

```bash
cd ~/koishi
docker compose logs -n 100 napcat
```

日志里会提示 WebUI 地址和 Token。远程服务器先建 SSH 隧道：

```bash
ssh -L 6099:127.0.0.1:6099 用户名@服务器
```

然后打开：

```text
http://127.0.0.1:6099/webui?token=你的NAPCAT_WEBUI_TOKEN
```

扫码登录 QQ。登录态会保存在 `data/napcat/qq`，重启容器一般不用重新扫码。

### 网络模式

脚本默认用 **正向 WebSocket**：Koishi 主动连 NapCat。

```text
Koishi ──ws://napcat:3001──> NapCat ──> QQ
```

如果要用反向 WebSocket（NapCat 主动连 Koishi），需要改 NapCat 网络配置，把目标指向 `koishi:5140` 的 OneBot 路径。新手不建议改。

### 安全

- 不要把 `6099` 或 `3001` 映射到 `0.0.0.0`；
- WebUI Token 泄露后，别人可以操作你的 QQ；
- 协议端有封号风险，别用主号；
- 定期备份 `data/napcat/qq`，换机可以少扫一次码。

---

## Caddy

### 作用

自动申请 Let's Encrypt 证书，把 HTTPS 请求反代到 Koishi 控制台，并给飞书等平台提供公网回调。

### 脚本怎么生成

- 选 Caddy 或填 `--domain` 时生成 `Caddyfile`；
- 默认反代 `koishi:5140`；
- 80/443 映射到宿主机；
- 证书数据落在 `data/caddy`（脚本会建目录）。

### 前提

- 域名已解析到服务器公网 IP；
- 服务器放行 80/443；
- 没有其它服务占用 80/443；
- 邮箱有效，Let's Encrypt 需要。

### 验证

```bash
cd ~/koishi
docker compose logs -f caddy
curl -I https://你的域名
```

证书签发失败常见原因：DNS 没生效、80 端口被墙、其它 Nginx/Apache 占端口、域名拼错。

### 不用 Caddy

可以自己用 Nginx/宝塔反代到 `127.0.0.1:5140`，但飞书回调必须是公网 HTTPS。

---

## 数据目录与备份

```text
~/koishi/data/
├── assets/          # 图片、语音
├── koishi.db        # SQLite
├── postgres/        # PostgreSQL
├── redis/           # Redis
├── napcat/          # QQ 登录态和配置
└── caddy/           # 证书
```

整目录备份：

```bash
tar czf koishi-backup-$(date +%F).tar.gz -C ~ koishi
```

恢复时停容器、解压、`docker compose up -d`。注意 `.env` 和 `koishi.yml` 里的密码/Token 要一起恢复，否则数据库连不上。

---

## 资源占用参考

| 配置 | 内存 | 磁盘 |
| --- | --- | --- |
| 仅 Koishi + SQLite | 200–400 MB | 300 MB 起 |
| + PostgreSQL | 400–700 MB | 1 GB 起 |
| + Redis | +50 MB | +100 MB |
| + NapCat | +300 MB | +500 MB |
| + Chromium（Puppeteer） | +500 MB | +1 GB |

1C1G 小机器建议先用 SQLite、不选 NapCat/Chromium；2C2G 以上再上全套。
