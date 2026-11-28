# 插件说明

脚本里共内置 **66 个插件条目**，按「基础 / 平台 / 群管 / AI / 内容 / 游戏 / 工具」分组。
基础层默认全装；平台适配器和数据库插件由前面的选择自动加入。

> 版本号来自仓库内置清单，实际安装会按 `^版本` 解析到最新兼容版。装完仍可在控制台「插件市场」搜索和升级。

## 基础（17 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `server` | `@koishijs/plugin-server@3.2.9` | HTTP/WebSocket 服务，控制台、Webhook、反向代理都依赖它 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `console` | `@koishijs/plugin-console@5.30.11` | Web 控制台，浏览器里管理机器人、看日志、改配置 | 操作：浏览器打开 http://服务器IP:5140/，首次进入按页面提示初始化管理员。 |
| `config` | `@koishijs/plugin-config@2.8.7` | 控制台里的可视化插件配置页，改参数不用手写 YAML | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `logger` | `@koishijs/plugin-logger@2.6.9` | 控制台日志面板，排错先看这里 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `insight` | `@koishijs/plugin-insight@3.5.2` | 运行状态与性能面板，查看内存、事件循环 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `status` | `@koishijs/plugin-status@7.4.10` | 在线状态与资源占用，控制台首页会显示 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `market` | `@koishijs/plugin-market@2.11.12` | 插件市场，装完还能一键搜索安装社区插件 | 操作：控制台左侧「插件市场」搜索插件、点安装；装完在「插件配置」启用。 |
| `help` | `@koishijs/plugin-help@2.4.6` | 帮助菜单：在聊天里发送 help 查看指令 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `admin` | `@koishijs/plugin-admin@2.0.0` | 管理员指令：权限、广播、用户管理等 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `http` | `@koishijs/plugin-http@0.6.3` | HTTP 请求服务，很多插件用它调用外部 API | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `commands` | `@koishijs/plugin-commands@3.5.5` | 指令系统与指令别名，聊天指令的基础 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `locales` | `@koishijs/plugin-locales@2.5.3` | 多语言支持，控制台和插件文案本地化 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `sandbox` | `@koishijs/plugin-sandbox@3.4.2` | 控制台沙盒，没接聊天平台也能先测试指令 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `assets-local` | `koishi-plugin-assets-local@3.3.2` | 把图片、语音等资源存到本地 data/assets | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `database-sqlite` | `@koishijs/plugin-database-sqlite@4.7.0` | SQLite 单文件数据库，零额外容器，适合单机/小群 | 脚本已写入连接参数；控制台里可改 host/端口/库名。 |
| `database-postgres` | `@koishijs/plugin-database-postgres@2.7.0` | PostgreSQL 数据库，适合多平台、多人长期使用 | 脚本已写入连接参数；控制台里可改 host/端口/库名。 |
| `database-mysql` | `@koishijs/plugin-database-mysql@6.7.0` | MySQL / MariaDB 数据库，适合已有数据库的环境 | 脚本已写入连接参数；控制台里可改 host/端口/库名。 |

## 平台（7 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `adapter-onebot` | `koishi-plugin-adapter-onebot@6.9.5` | QQ OneBot 11 适配器，对接 NapCat/go-cqhttp 等协议端 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-qq` | `@koishijs/plugin-adapter-qq@4.14.0` | QQ 官方机器人适配器，支持群和频道 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-telegram` | `@koishijs/plugin-adapter-telegram@4.5.11` | Telegram 平台适配器 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-discord` | `@koishijs/plugin-adapter-discord@4.6.2` | Discord 平台适配器 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-kook` | `@koishijs/plugin-adapter-kook@4.8.1` | KOOK（开黑啦）平台适配器 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-lark` | `@koishijs/plugin-adapter-lark@3.12.5` | 飞书 / Lark 平台适配器，需要公网 HTTPS 回调 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |
| `adapter-satori` | `@koishijs/plugin-adapter-satori@1.5.1` | Satori 协议适配器，对接已有 Satori 服务端 | 脚本已写入凭证；控制台里可改 Token、回调地址。 |

## 群管（8 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `group-welcome` | `koishi-plugin-group-welcome@1.0.1` | 新人入群自动欢迎，可配置文案和图片 | 操作：控制台 → group-welcome，填欢迎文案/图片；触发事件选 group-member-added。 |
| `group-verification` | `koishi-plugin-group-verification@1.0.39` | 入群验证，防止广告号/机器人批量进群 | 操作：控制台 → group-verification，设置验证方式（按钮/算术/邀请码），再在群里发验证指令。 |
| `anti-repeat` | `koishi-plugin-anti-repeat@1.1.2` | 防复读，检测连续相同消息并打断 | 操作：控制台 → anti-repeat，设置触发次数和惩罚方式（撤回/禁言）。 |
| `keyword-reply` | `koishi-plugin-keyword-reply@0.0.1` | 关键词自动回复，配置关键词和回复内容 | 操作：控制台 → keyword-reply，添加「关键词 → 回复」；支持正则的版本按插件说明填。 |
| `group-manage` | `koishi-plugin-group-manage@1.5.0` | 群管理合集：改群名、设管理员、清理成员等 | 操作：先给机器人群管理员；控制台里按需开启改群名、设管理员、清理成员等子功能。 |
| `mute` | `koishi-plugin-mute@1.0.1` | 禁言/解禁，支持按分钟设置时长 | 操作：群内发「禁言 @某人 10」测试；命令名以控制台显示的为准。 |
| `batchkick` | `koishi-plugin-batchkick@1.0.5` | 批量踢人，适合清理长期不活跃成员 | 操作：先在控制台设置白名单/保护对象，再执行批量踢人，避免误踢。 |
| `group-notice` | `koishi-plugin-group-notice@0.0.6` | 群公告发布与定时提醒 | 操作：控制台填公告内容/定时规则；确认机器人是群管理员才能发公告。 |

## AI（9 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `chatluna` | `koishi-plugin-chatluna@1.4.5` | ChatLuna 核心，接入大模型做多轮聊天 | 操作：控制台 → chatluna，先在「模型平台」添加 API Key，再选默认模型；不要在这里硬编码密钥。 |
| `chatluna-openai-adapter` | `koishi-plugin-chatluna-openai-adapter@1.4.3` | OpenAI / 兼容 API 模型适配器 | 操作：在 chatluna 的模型平台选 OpenAI，填 BaseURL/Key/模型名；兼容接口把 BaseURL 换成 /v1 地址。 |
| `chatluna-deepseek-adapter` | `koishi-plugin-chatluna-deepseek-adapter@1.4.2` | DeepSeek 模型适配器，国内访问较快 | 操作：在 chatluna 模型平台选 DeepSeek，填 API Key；国内服务器一般可直连。 |
| `chatluna-doubao-adapter` | `koishi-plugin-chatluna-doubao-adapter@1.4.1` | 豆包/火山方舟模型适配器 | 操作：在 chatluna 模型平台选豆包/火山方舟，填 AK/SK 和模型接入点。 |
| `chatluna-character` | `koishi-plugin-chatluna-character@0.0.235` | 人设卡：给机器人设定性格、口癖、背景 | 操作：控制台 → chatluna-character，导入人设卡或手写设定；再在聊天里切换角色。 |
| `chatluna-long-memory` | `koishi-plugin-chatluna-long-memory@1.4.0` | 长期记忆，让机器人记住群友和对话 | 操作：依赖数据库；控制台设置记忆条数/摘要模型，群聊越多越要控制上下文长度。 |
| `chatluna-search-service` | `koishi-plugin-chatluna-search-service@1.4.0` | 联网搜索服务，让模型回答实时问题 | 操作：控制台填搜索 API（如 Bing/Serper）的 Key；不填只能靠模型自身知识。 |
| `openai-api` | `koishi-plugin-openai-api@1.1.4` | 对外提供 OpenAI 兼容 API，可接其他客户端 | 操作：控制台设置访问 Token 和默认模型；这是对外提供 API，别把端口裸奔到公网。 |
| `image-search` | `koishi-plugin-image-search@4.3.2` | 图片搜索/以图搜图，通常需要 Puppeteer | 操作：控制台选搜图源；依赖 Puppeteer，先确认截图插件能正常工作。 |

## 内容（8 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `bilibili-notify` | `koishi-plugin-bilibili-notify@5.2.1` | B 站动态、直播、视频更新推送到群 | 操作：控制台添加 UP 主 UID/直播间号，再选推送目标群；B 站风控时换 Cookie。 |
| `bilibili-videolink-analysis` | `koishi-plugin-bilibili-videolink-analysis@2.2.3` | 自动解析 B 站视频/直播链接并发送卡片 | 操作：默认解析群里的 B 站链接；控制台可开关卡片样式、是否下载视频。 |
| `rss` | `koishi-plugin-rss@3.0.1` | RSS/Atom 订阅，把博客、新闻、论坛更新推到群 | 操作：控制台添加 RSS/Atom URL 和推送目标；支持定时抓取，别把间隔设太短。 |
| `github` | `koishi-plugin-github@5.5.1` | GitHub 仓库动态、Issue/PR、Release 推送 | 操作：控制台添加 owner/repo 和要推送的事件（push/issue/pr/release）。 |
| `music-link` | `koishi-plugin-music-link@1.7.31` | 点歌/音乐链接解析，支持多个音源 | 操作：控制台选音源；QQ/网易云等音源可能需要 Cookie，按插件提示填。 |
| `pixiv` | `koishi-plugin-pixiv@1.0.1` | Pixiv 随机图/排行榜，部分内容需要登录 Cookie | 操作：控制台填 Pixiv Cookie（可选）；R18 内容需要在插件里单独开启并遵守群规。 |
| `meme` | `koishi-plugin-meme@2.2.3` | 表情包生成器，群友发文字生成梗图 | 操作：群内发「表情包列表」查看可用模板；控制台可导入自定义模板。 |
| `weather` | `koishi-plugin-weather@2.0.4` | 天气查询与预报，支持城市名 | 操作：群内发「天气 成都」测试；控制台可设默认城市和 API 源。 |

## 游戏（8 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `chess` | `koishi-plugin-chess@4.3.0` | 国际象棋对局，支持人机/双人 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `cchess` | `koishi-plugin-cchess@2.6.0` | 中国象棋对局 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `guess-number` | `koishi-plugin-guess-number@1.2.1` | 猜数字小游戏，适合群里活跃气氛 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `wordle-game` | `koishi-plugin-wordle-game@4.4.0` | Wordle 猜单词，每日一局 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `undercover-game` | `koishi-plugin-undercover-game@0.4.0` | 谁是卧底，多人文字推理游戏 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `game-mini` | `koishi-plugin-game-mini@0.4.3` | 小游戏合集，包含多种快速玩法 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `signin` | `koishi-plugin-signin@1.0.6` | 每日签到，通常和经济系统一起用 | 操作：依赖数据库；群内发「签到」测试，控制台可设金币/连续签到奖励。 |
| `economy` | `koishi-plugin-smmcat-economy@0.1.7` | 经济系统：金币、转账、商店等 | 操作：依赖数据库；先初始化货币名称，再开转账/商店；别和经济类插件重复装。 |

## 工具（9 个）

| 插件 key | 包名 @ 版本 | 用途 | 装完怎么配 |
| --- | --- | --- | --- |
| `puppeteer` | `koishi-plugin-puppeteer@3.9.0` | 网页截图/渲染，图片卡片类插件常依赖它（镜像会变大） | 操作：镜像已装 Chromium；控制台测试截图。首次构建会下载较多系统包，耐心等。 |
| `canvas` | `koishi-plugin-canvas@0.2.2` | Canvas 绘图，部分图片/战绩插件依赖（需要系统绘图库） | 操作：镜像已装绘图库；若插件报 so 文件缺失，看 docker compose logs 里的库名再补。 |
| `cron` | `koishi-plugin-cron@3.1.0` | cron 表达式定时任务，比 schedule 更灵活 | 操作：控制台添加 cron 表达式和要执行的指令；时区已在容器里设为 Asia/Shanghai。 |
| `markdown` | `koishi-plugin-markdown@1.1.1` | Markdown 渲染，把文本转成排版好的图片 | 控制台 → 插件配置，按表单填；先保持默认跑通。 |
| `translate` | `koishi-plugin-smmcat-translate@0.1.2` | 多语翻译，支持回复/引用翻译 | 操作：控制台选翻译源（百度/有道等）并填 Key；回复或引用消息即可翻译。 |
| `tts` | `koishi-plugin-universal-tts@1.0.2` | 文字转语音，需要先配置 TTS 服务 | 操作：控制台配置 TTS 服务地址/Key；没有服务时插件不会发声。 |
| `monitor` | `@koishijs/plugin-monitor@1.0.0-rc.1` | 资源监控：CPU、内存、磁盘使用率 | 操作：控制台看资源曲线；告警阈值按服务器配置设置，别设太敏感。 |
| `forward` | `@koishijs/plugin-forward@2.3.0` | 消息转发/合并转发，跨群同步常用 | 操作：控制台添加转发规则（来源群 → 目标群）；先小范围测试避免刷屏。 |
| `broadcast` | `@koishijs/plugin-broadcast@1.1.4` | 广播消息到多个群/频道 | 操作：控制台选目标群/频道，发广播前先用一个小群测试。 |

## 插件搭配建议

- **QQ 群起步**：基础层 + `adapter-onebot` + `group-welcome` + `anti-repeat` + `keyword-reply` + `help`。
- **内容运营**：`bilibili-notify` + `rss` + `github` + `music-link` + `weather`。
- **AI 群聊**：`chatluna` + 一个模型适配器（OpenAI/DeepSeek/豆包）+ `chatluna-character` + `chatluna-long-memory`。
- **图片类插件**：先装 `puppeteer`；需要本地绘图的再加 `canvas`。镜像会明显变大。
- **游戏/经济**：`signin` + `economy` 要一起用；`chess`/`cchess`/`guess-number` 按群氛围选。

## 注意

- 插件 key 写短名（如 `adapter-onebot`），不要写完整包名；Koishi 会按包名映射加载。
- 同一个功能不要装两个同类插件（例如两个签到、两个经济），容易抢指令。
- 需要数据库的插件（签到、经济、长期记忆）必须先选 SQLite 或 PostgreSQL。
- 需要 Chromium 的插件（`puppeteer`、`image-search`、`markdown`）首次构建会下载系统包，慢是正常的。
