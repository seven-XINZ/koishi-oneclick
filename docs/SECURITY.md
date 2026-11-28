# 安全说明

这个脚本会生成带密码和 Token 的文件，并且默认让控制台监听公网。请至少读一遍下面的内容。

---

## 密钥在哪里

| 文件 | 内容 | 权限 |
| --- | --- | --- |
| `~/koishi/.env` | 数据库密码、Redis 密码、NapCat WebUI Token、Caddy 配置 | `600` |
| `~/koishi/koishi.yml` | 平台 Token、AppSecret、数据库密码 | `600` |
| `~/koishi/data/napcat/qq` | QQ 登录态 | 目录权限 |
| `~/koishi/data/caddy` | 证书私钥 | 目录权限 |

这些都不要提交到 Git、不要发到群里、不要截图外传。

仓库里的 `.gitignore` 已排除 `.env`、`data/`、`*.log` 等，但**你如果把安装目录直接 `git init`，仍要自己确认**。

---

## 公网暴露面

默认：

- Koishi 控制台 `0.0.0.0:5140`
- Caddy `0.0.0.0:80/443`
- NapCat WebUI `127.0.0.1:6099`
- NapCat OneBot `127.0.0.1:3001`
- PostgreSQL / Redis 不映射到宿主机

### 建议

1. 云服务器安全组只放行 `22`、`80`、`443`；不要放行 `5140`。
2. 用 Caddy/Nginx 反代到 `127.0.0.1:5140`，或者把 `.env` 改成：

   ```env
   KOISHI_BIND=127.0.0.1
   ```

3. 控制台首次进入设置强密码，不要用 `admin/admin`。
4. 不要映射 NapCat 的 `6099`/`3001` 到公网。
5. 如果必须公网访问控制台，至少加 HTTP Basic Auth、IP 白名单或 VPN。

---

## 账号与权限

- QQ 协议端用**小号**，不要用主号；协议端有风控和封号风险。
- 给机器人的群权限够用就行：能发消息、撤回、禁言；不需要就给“管理员”。
- 不要把服务器 root 密码、SSH 私钥、平台 Token 放在同一个地方。
- 多人协作时，用控制台的管理员/权限系统，不要共用 root。

---

## Token 轮换

怀疑泄露时，按平台操作：

| 平台 | 重置位置 |
| --- | --- |
| Telegram | BotFather `/revoke` |
| Discord | 开发者后台 Bot → Reset Token |
| KOOK | 开发者平台应用详情 → 重置 Bot Token |
| 飞书 | 开放平台凭证页 → 重置 App Secret |
| QQ 官方 | 开放平台开发设置 → 重置 Secret |
| NapCat | 改 `.env` 的 `NAPCAT_WEBUI_TOKEN` 后 `docker compose up -d` |
| 数据库 | 改 `.env` 密码，进库 `ALTER USER`，再重启 |

---

## 供应链

- 插件来自 npm / Koishi 插件市场；装第三方插件前看仓库、Star、最近更新。
- 不要随便运行来源不明的 `install.sh`、`postinstall` 脚本。
- 本仓库脚本只做这些事：检测/安装 Docker、生成配置文件、`docker compose build/up`；不额外上传数据。
- 生产环境建议锁定版本，不要全部 `latest`。

---

## 备份

- 定期打包 `~/koishi`，但备份文件也含密钥，妥善保管。
- 数据库单独备份见 [CONTAINERS.md](CONTAINERS.md)。
- 备份不要放在同一台机器上；至少异地一份。

---

## 出问题怎么办

1. 先断公网入口（关安全组/停 Caddy）；
2. 重置泄露的 Token；
3. 看日志确认没有异常登录；
4. 必要时重建容器、换密码；
5. 保留证据，别直接删日志。

更多见 [TROUBLESHOOTING.md](TROUBLESHOOTING.md)。
