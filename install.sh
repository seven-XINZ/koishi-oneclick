#!/usr/bin/env bash
# =============================================================================
# Koishi OneClick Installer
# 从零安装 Koishi：交互式选平台、选插件、配参数、拉可选容器，最后自动装机。
#
# 设计原则：
#   1. 只有一个脚本，下载后直接跑，不依赖仓库里的其它文件。
#   2. 每一步都显示“这是干什么的”，插件和配置都写中文注释。
#   3. 生成标准 Docker Compose 项目，数据全部落在安装目录，方便备份和迁移。
#   4. 默认只监听本机可访问的服务（NapCat WebUI）避免把管理面暴露到公网。
#
# 支持：Linux x86_64 / arm64、WSL2、Docker Compose v2。
# 用法：bash install.sh
# 干跑：bash install.sh --dry-run --demo
# =============================================================================

set -Eeuo pipefail

# 安装器要以 root 运行：需要装 Docker、写系统目录、起容器。
# help/version 不执行安装，允许普通用户查看。
if [ "$(id -u)" -ne 0 ]; then
  case "${1:-}" in
    -h|--help|-V|--version) ;;
    *)
      cat >&2 <<'ROOTEOF'
[失败] 本脚本必须用 root 运行，普通用户会立即停止。

Debian / Ubuntu：
  sudo -i
  bash install.sh

RHEL / CentOS / Rocky / AlmaLinux：
  sudo -i        # 或 su -
  bash install.sh

其它 Linux：
  切换到 root（su - 或发行版对应的提权方式）后运行。

不要只用 sudo 执行单条命令，建议先 sudo -i 进入 root shell，
这样安装目录、Docker 组和后续命令都在同一个 root 会话里。
ROOTEOF
      exit 1
      ;;
  esac
fi

APP_NAME="koishi-oneclick"
APP_VERSION="1.0.0"
REPO_URL="https://github.com/seven-XINZ/koishi-oneclick"
KOISHI_IMAGE="node:22-bookworm-slim"
KOISHI_VERSION="4.18.11"
DEFAULT_DIR="${HOME}/koishi"
DEFAULT_PORT="5140"
DEFAULT_TZ="Asia/Shanghai"

# 运行状态
INSTALL_DIR="$DEFAULT_DIR"
KOISHI_PORT="$DEFAULT_PORT"
KOISHI_BIND="0.0.0.0"
TZ_NAME="$DEFAULT_TZ"
DRY_RUN=0
NON_INTERACTIVE=0
SKIP_DOCKER=0
DEMO=0
AUTO_START=1
DOMAIN=""
ACME_EMAIL=""
DB_KIND="sqlite"
PG_CONTAINER=0
PG_HOST="postgres"
PG_PORT="5432"
PG_DB="koishi"
PG_USER="koishi"
PG_PASSWORD=""
MYSQL_HOST=""
MYSQL_PORT="3306"
MYSQL_DB="koishi"
MYSQL_USER="koishi"
MYSQL_PASSWORD=""
REDIS_CONTAINER=0
REDIS_PASSWORD=""
NAPCAT=0
NAPCAT_QQ=""
NAPCAT_WEBUI_TOKEN=""
CADDY=0
GITHUB_TOKEN=""
PLATFORM_ONEBOT=0
PLATFORM_QQ=0
PLATFORM_TELEGRAM=0
PLATFORM_DISCORD=0
PLATFORM_KOOK=0
PLATFORM_LARK=0
PLATFORM_SATORI=0
ONEBOT_SELF_ID=""
ONEBOT_ENDPOINT=""
ONEBOT_TOKEN=""
QQ_ID=""
QQ_KEY=""
QQ_TOKEN=""
QQ_SANDBOX="false"
TELEGRAM_TOKEN=""
DISCORD_TOKEN=""
KOOK_TOKEN=""
LARK_APP_ID=""
LARK_APP_SECRET=""
LARK_ENCRYPT_KEY=""
LARK_VERIFICATION_TOKEN=""
LARK_SELF_URL=""
SATORI_ENDPOINT=""
SATORI_TOKEN=""

# Docker / Compose 命令数组
DOCKER=(docker)
COMPOSE=(docker compose)

# -----------------------------------------------------------------------------
# 输出与交互
# -----------------------------------------------------------------------------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_RED=$'\033[31m'; C_CYAN=$'\033[36m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_CYAN=""
fi

msg()  { printf '%s\n' "$*"; }
ok()   { printf '%s[ OK ]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s[注意]%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()  { printf '%s[失败]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
title(){ printf '\n%s%s%s\n' "$C_BOLD$C_CYAN" "$*" "$C_RESET"; }
dim()  { printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }

on_error() {
  local line="$1" cmd="$2"
  printf '\n%s[失败]%s 第 %s 行执行出错：%s\n' "$C_RED" "$C_RESET" "$line" "$cmd" >&2
  printf '排查建议：\n  1) 查看日志：cd "%s" && %s logs --tail=100\n' "$INSTALL_DIR" "${COMPOSE[*]}" >&2
  printf '  2) 重新运行会备份旧配置，不会删除 data/ 数据。\n' >&2
  exit 1
}
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

ask() {
  # ask "问题" "默认值" -> stdout
  local prompt="$1" default="${2:-}" answer=""
  if [ "$NON_INTERACTIVE" -eq 1 ]; then
    printf '%s' "$default"
    return 0
  fi
  if [ -n "$default" ]; then
    printf '%s %s[%s]%s: ' "$prompt" "$C_DIM" "$default" "$C_RESET" >&2
  else
    printf '%s: ' "$prompt" >&2
  fi
  IFS= read -r answer </dev/tty || answer=""
  printf '%s' "${answer:-$default}"
}

ask_secret() {
  local prompt="$1" default="${2:-}" answer=""
  if [ "$NON_INTERACTIVE" -eq 1 ]; then
    printf '%s' "$default"
    return 0
  fi
  printf '%s %s（直接回车可自动生成/留空）%s: ' "$prompt" "$C_DIM" "$C_RESET" >&2
  IFS= read -r answer </dev/tty || answer=""
  printf '%s' "${answer:-$default}"
}

confirm() {
  local prompt="$1" default="${2:-y}" answer
  answer=$(ask "$prompt (y/n)" "$default")
  case "${answer,,}" in
    y|yes|是) return 0 ;;
    *) return 1 ;;
  esac
}

press_enter() {
  [ "$NON_INTERACTIVE" -eq 1 ] && return 0
  printf '%s按回车继续…%s' "$C_DIM" "$C_RESET" >&2
  IFS= read -r _ </dev/tty || true
}

gen_secret() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 16
  else
    head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24
  fi
}

yaml_q() {
  # 生成安全的 YAML 双引号字符串
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '"%s"' "$s"
}

strip_scheme() {
  local d="$1"
  d="${d#http://}"; d="${d#https://}"
  d="${d%%/*}"
  printf '%s' "$d"
}

is_domain() {
  local d="$1"
  [[ "$d" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] && [[ "$d" == *.* ]]
}

# -----------------------------------------------------------------------------
# 菜单
# -----------------------------------------------------------------------------
CHOICE=1
MULTI_INDEXES=()

choose_one() {
  local title_text="$1" default="$2"; shift 2
  local -a opts=("$@")
  local n=${#opts[@]} i answer
  CHOICE="$default"
  [ "$NON_INTERACTIVE" -eq 1 ] && return 0
  printf '\n%s\n' "$title_text" >&2
  for ((i=1; i<=n; i++)); do
    printf '  %s%2d%s) %s\n' "$C_CYAN" "$i" "$C_RESET" "${opts[$((i-1))]}" >&2
  done
  for _ in 1 2 3; do
    printf '请选择 %s[%s]%s: ' "$C_DIM" "$default" "$C_RESET" >&2
    IFS= read -r answer </dev/tty || answer=""
    answer="${answer:-$default}"
    if [[ "$answer" =~ ^[0-9]+$ ]] && [ "$answer" -ge 1 ] && [ "$answer" -le "$n" ]; then
      CHOICE="$answer"; return 0
    fi
    printf '%s输入无效，请输入 1-%s 的数字。%s\n' "$C_YELLOW" "$n" "$C_RESET" >&2
  done
  printf '%s连续输入无效，使用默认值 %s。%s\n' "$C_YELLOW" "$default" "$C_RESET" >&2
  CHOICE="$default"
}

choose_multi() {
  # choose_multi "标题" "默认(如 1,3 / all / none)" "item1" "item2"
  local title_text="$1" default="$2"; shift 2
  local -a items=("$@")
  local n=${#items[@]} i answer token start end seen=" "
  MULTI_INDEXES=()
  [ "$NON_INTERACTIVE" -eq 1 ] && answer="$default" || answer=""
  if [ "$NON_INTERACTIVE" -eq 0 ]; then
    printf '\n%s\n' "$title_text" >&2
    for ((i=1; i<=n; i++)); do
      printf '  %s%2d%s) %s\n' "$C_CYAN" "$i" "$C_RESET" "${items[$((i-1))]}" >&2
    done
    printf '输入编号，逗号分隔（如 1,3,5-7）；all=全选，0=不选 %s[%s]%s: ' "$C_DIM" "$default" "$C_RESET" >&2
    IFS= read -r answer </dev/tty || answer=""
    answer="${answer:-$default}"
  fi
  if [ -z "$answer" ]; then return 0; fi
  for token in ${answer//,/ }; do
    token="${token// /}"
    case "$token" in
      all|ALL|a|A)
        for ((i=1; i<=n; i++)); do
          if [[ "$seen" != *" $i "* ]]; then MULTI_INDEXES+=("$i"); seen+="$i "; fi
        done ;;
      none|NONE|0) ;;
      *-*)
        start="${token%-*}"; end="${token#*-}"
        if [[ "$start" =~ ^[0-9]+$ ]] && [[ "$end" =~ ^[0-9]+$ ]]; then
          for ((i=start; i<=end; i++)); do
            if [ "$i" -ge 1 ] && [ "$i" -le "$n" ] && [[ "$seen" != *" $i "* ]]; then
              MULTI_INDEXES+=("$i"); seen+="$i "
            fi
          done
        fi ;;
      *)
        if [[ "$token" =~ ^[0-9]+$ ]] && [ "$token" -ge 1 ] && [ "$token" -le "$n" ] && [[ "$seen" != *" $token "* ]]; then
          MULTI_INDEXES+=("$token"); seen+="$token "
        fi ;;
    esac
  done
}

# -----------------------------------------------------------------------------
# 插件目录
# 格式：key|包名|版本|分组|一句话说明|配置类型
# -----------------------------------------------------------------------------
CATALOG=(
# 基础层：默认全装
"server|@koishijs/plugin-server|3.2.9|基础|HTTP/WebSocket 服务，控制台、Webhook、反向代理都依赖它|none"
"console|@koishijs/plugin-console|5.30.11|基础|Web 控制台，浏览器里管理机器人、看日志、改配置|none"
"config|@koishijs/plugin-config|2.8.7|基础|控制台里的可视化插件配置页，改参数不用手写 YAML|none"
"logger|@koishijs/plugin-logger|2.6.9|基础|控制台日志面板，排错先看这里|none"
"insight|@koishijs/plugin-insight|3.5.2|基础|运行状态与性能面板，查看内存、事件循环|none"
"status|@koishijs/plugin-status|7.4.10|基础|在线状态与资源占用，控制台首页会显示|none"
"market|@koishijs/plugin-market|2.11.12|基础|插件市场，装完还能一键搜索安装社区插件|none"
"help|@koishijs/plugin-help|2.4.6|基础|帮助菜单：在聊天里发送 help 查看指令|none"
"admin|@koishijs/plugin-admin|2.0.0|基础|管理员指令：权限、广播、用户管理等|none"
"http|@koishijs/plugin-http|0.6.3|基础|HTTP 请求服务，很多插件用它调用外部 API|none"
"commands|@koishijs/plugin-commands|3.5.5|基础|指令系统与指令别名，聊天指令的基础|none"
"locales|@koishijs/plugin-locales|2.5.3|基础|多语言支持，控制台和插件文案本地化|none"
"sandbox|@koishijs/plugin-sandbox|3.4.2|基础|控制台沙盒，没接聊天平台也能先测试指令|none"
"assets-local|koishi-plugin-assets-local|3.3.2|基础|把图片、语音等资源存到本地 data/assets|assets"
# 数据库与平台适配器按选择结果加入
"database-sqlite|@koishijs/plugin-database-sqlite|4.7.0|基础|SQLite 单文件数据库，零额外容器，适合单机/小群|database-sqlite"
"database-postgres|@koishijs/plugin-database-postgres|2.7.0|基础|PostgreSQL 数据库，适合多平台、多人长期使用|database-postgres"
"database-mysql|@koishijs/plugin-database-mysql|6.7.0|基础|MySQL / MariaDB 数据库，适合已有数据库的环境|database-mysql"
"adapter-onebot|koishi-plugin-adapter-onebot|6.9.5|平台|QQ OneBot 11 适配器，对接 NapCat/go-cqhttp 等协议端|adapter-onebot"
"adapter-qq|@koishijs/plugin-adapter-qq|4.14.0|平台|QQ 官方机器人适配器，支持群和频道|adapter-qq"
"adapter-telegram|@koishijs/plugin-adapter-telegram|4.5.11|平台|Telegram 平台适配器|adapter-telegram"
"adapter-discord|@koishijs/plugin-adapter-discord|4.6.2|平台|Discord 平台适配器|adapter-discord"
"adapter-kook|@koishijs/plugin-adapter-kook|4.8.1|平台|KOOK（开黑啦）平台适配器|adapter-kook"
"adapter-lark|@koishijs/plugin-adapter-lark|3.12.5|平台|飞书 / Lark 平台适配器，需要公网 HTTPS 回调|adapter-lark"
"adapter-satori|@koishijs/plugin-adapter-satori|1.5.1|平台|Satori 协议适配器，对接已有 Satori 服务端|adapter-satori"
# 群管运营
"group-welcome|koishi-plugin-group-welcome|1.0.1|群管|新人入群自动欢迎，可配置文案和图片|none"
"group-verification|koishi-plugin-group-verification|1.0.39|群管|入群验证，防止广告号/机器人批量进群|none"
"anti-repeat|koishi-plugin-anti-repeat|1.1.2|群管|防复读，检测连续相同消息并打断|none"
"keyword-reply|koishi-plugin-keyword-reply|0.0.1|群管|关键词自动回复，配置关键词和回复内容|none"
"group-manage|koishi-plugin-group-manage|1.5.0|群管|群管理合集：改群名、设管理员、清理成员等|none"
"mute|koishi-plugin-mute|1.0.1|群管|禁言/解禁，支持按分钟设置时长|none"
"batchkick|koishi-plugin-batchkick|1.0.5|群管|批量踢人，适合清理长期不活跃成员|none"
"group-notice|koishi-plugin-group-notice|0.0.6|群管|群公告发布与定时提醒|none"
# AI 对话
"chatluna|koishi-plugin-chatluna|1.4.5|AI|ChatLuna 核心，接入大模型做多轮聊天|none"
"chatluna-openai-adapter|koishi-plugin-chatluna-openai-adapter|1.4.3|AI|OpenAI / 兼容 API 模型适配器|none"
"chatluna-deepseek-adapter|koishi-plugin-chatluna-deepseek-adapter|1.4.2|AI|DeepSeek 模型适配器，国内访问较快|none"
"chatluna-doubao-adapter|koishi-plugin-chatluna-doubao-adapter|1.4.1|AI|豆包/火山方舟模型适配器|none"
"chatluna-character|koishi-plugin-chatluna-character|0.0.235|AI|人设卡：给机器人设定性格、口癖、背景|none"
"chatluna-long-memory|koishi-plugin-chatluna-long-memory|1.4.0|AI|长期记忆，让机器人记住群友和对话|none"
"chatluna-search-service|koishi-plugin-chatluna-search-service|1.4.0|AI|联网搜索服务，让模型回答实时问题|none"
"openai-api|koishi-plugin-openai-api|1.1.4|AI|对外提供 OpenAI 兼容 API，可接其他客户端|none"
"image-search|koishi-plugin-image-search|4.3.2|AI|图片搜索/以图搜图，通常需要 Puppeteer|none"
# 内容订阅
"bilibili-notify|koishi-plugin-bilibili-notify|5.2.1|内容|B 站动态、直播、视频更新推送到群|none"
"bilibili-videolink-analysis|koishi-plugin-bilibili-videolink-analysis|2.2.3|内容|自动解析 B 站视频/直播链接并发送卡片|none"
"rss|koishi-plugin-rss|3.0.1|内容|RSS/Atom 订阅，把博客、新闻、论坛更新推到群|none"
"github|koishi-plugin-github|5.5.1|内容|GitHub 仓库动态、Issue/PR、Release 推送|github"
"music-link|koishi-plugin-music-link|1.7.31|内容|点歌/音乐链接解析，支持多个音源|none"
"pixiv|koishi-plugin-pixiv|1.0.1|内容|Pixiv 随机图/排行榜，部分内容需要登录 Cookie|none"
"meme|koishi-plugin-meme|2.2.3|内容|表情包生成器，群友发文字生成梗图|none"
"weather|koishi-plugin-weather|2.0.4|内容|天气查询与预报，支持城市名|none"
# 游戏娱乐
"chess|koishi-plugin-chess|4.3.0|游戏|国际象棋对局，支持人机/双人|none"
"cchess|koishi-plugin-cchess|2.6.0|游戏|中国象棋对局|none"
"guess-number|koishi-plugin-guess-number|1.2.1|游戏|猜数字小游戏，适合群里活跃气氛|none"
"wordle-game|koishi-plugin-wordle-game|4.4.0|游戏|Wordle 猜单词，每日一局|none"
"undercover-game|koishi-plugin-undercover-game|0.4.0|游戏|谁是卧底，多人文字推理游戏|none"
"game-mini|koishi-plugin-game-mini|0.4.3|游戏|小游戏合集，包含多种快速玩法|none"
"signin|koishi-plugin-signin|1.0.6|游戏|每日签到，通常和经济系统一起用|none"
"economy|koishi-plugin-smmcat-economy|0.1.7|游戏|经济系统：金币、转账、商店等|none"
# 工具增强
"puppeteer|koishi-plugin-puppeteer|3.9.0|工具|网页截图/渲染，图片卡片类插件常依赖它（镜像会变大）|none"
"canvas|koishi-plugin-canvas|0.2.2|工具|Canvas 绘图，部分图片/战绩插件依赖（需要系统绘图库）|none"
"cron|koishi-plugin-cron|3.1.0|工具|cron 表达式定时任务，比 schedule 更灵活|none"
"markdown|koishi-plugin-markdown|1.1.1|工具|Markdown 渲染，把文本转成排版好的图片|none"
"translate|koishi-plugin-smmcat-translate|0.1.2|工具|多语翻译，支持回复/引用翻译|none"
"tts|koishi-plugin-universal-tts|1.0.2|工具|文字转语音，需要先配置 TTS 服务|none"
"monitor|@koishijs/plugin-monitor|1.0.0-rc.1|工具|资源监控：CPU、内存、磁盘使用率|none"
"forward|@koishijs/plugin-forward|2.3.0|工具|消息转发/合并转发，跨群同步常用|none"
"broadcast|@koishijs/plugin-broadcast|1.1.4|工具|广播消息到多个群/频道|none"
)

declare -A PKG_OF=() VER_OF=() GROUP_OF=() DESC_OF=() CFG_OF=()
declare -A SEL_PLUGIN=()
PLUGIN_ORDER=()

load_catalog() {
  local line key pkg ver group desc cfg
  for line in "${CATALOG[@]}"; do
    IFS='|' read -r key pkg ver group desc cfg <<<"$line"
    PKG_OF["$key"]="$pkg"
    VER_OF["$key"]="$ver"
    GROUP_OF["$key"]="$group"
    DESC_OF["$key"]="$desc"
    CFG_OF["$key"]="$cfg"
    PLUGIN_ORDER+=("$key")
  done
}

add_plugin() {
  local key="$1"
  if [ -z "${PKG_OF[$key]:-}" ]; then
    warn "内部错误：未知插件 $key"
    return 0
  fi
  SEL_PLUGIN["$key"]=1
}

select_plugins_in_group() {
  local group="$1" default="$2"
  local -a keys=() items=()
  local key i
  for key in "${PLUGIN_ORDER[@]}"; do
    if [ "${GROUP_OF[$key]}" = "$group" ]; then
      keys+=("$key")
      items+=("$key (${PKG_OF[$key]}) — ${DESC_OF[$key]}")
    fi
  done
  [ "${#keys[@]}" -eq 0 ] && return 0
  choose_multi "选择「${group}」插件" "$default" "${items[@]}"
  for i in "${MULTI_INDEXES[@]}"; do
    add_plugin "${keys[$((i-1))]}"
  done
}

select_plugin_bundles() {
  title "第 4 步 / 选插件"
  dim "基础层已经默认全装。下面按用途打包，怕麻烦直接选推荐；想精简选 0。"
  # 基础层默认全装；数据库插件由第 2 步单独选择，不能在这里全加，否则冲突。
  local basic
  for basic in "${PLUGIN_ORDER[@]}"; do
    if [ "${GROUP_OF[$basic]}" = "基础" ] && [[ "$basic" != database-* ]]; then
      add_plugin "$basic"
    fi
  done
  choose_multi "要装哪些插件包（可多选）" "1,3" \
    "群管运营：欢迎、验证、防复读、关键词回复、禁言、公告" \
    "AI 对话：ChatLuna、OpenAI/DeepSeek/豆包、人设、长期记忆" \
    "内容订阅：B 站推送、RSS、GitHub、点歌、Pixiv、表情包、天气" \
    "游戏娱乐：象棋、猜数字、Wordle、谁是卧底、签到、经济" \
    "工具增强：Puppeteer、Canvas、cron、Markdown、翻译、TTS、监控" \
    "自定义：逐个分组挑选"
  local idx
  for idx in "${MULTI_INDEXES[@]}"; do
    case "$idx" in
      1) select_plugins_in_group "群管" "all" ;;
      2) select_plugins_in_group "AI" "none" ;;
      3) select_plugins_in_group "内容" "all" ;;
      4) select_plugins_in_group "游戏" "none" ;;
      5) select_plugins_in_group "工具" "none" ;;
      6)
        select_plugins_in_group "群管" "all"
        select_plugins_in_group "AI" "none"
        select_plugins_in_group "内容" "none"
        select_plugins_in_group "游戏" "none"
        select_plugins_in_group "工具" "none" ;;
    esac
  done

  # 自动补齐依赖
  if [ -n "${SEL_PLUGIN[chatluna-openai-adapter]:-}" ] || [ -n "${SEL_PLUGIN[chatluna-deepseek-adapter]:-}" ] || [ -n "${SEL_PLUGIN[chatluna-doubao-adapter]:-}" ] || [ -n "${SEL_PLUGIN[chatluna-character]:-}" ]; then
    add_plugin "chatluna"
  fi
  if [ -n "${SEL_PLUGIN[image-search]:-}" ]; then
    add_plugin "puppeteer"
    add_plugin "canvas"
    warn "图片搜索已勾选，自动补装 Puppeteer + Canvas，镜像会明显变大。"
  fi
  if [ -n "${SEL_PLUGIN[chatluna-search-service]:-}" ]; then
    add_plugin "chatluna"
  fi

  # GitHub Token 可选
  if [ -n "${SEL_PLUGIN[github]:-}" ] && [ "$NON_INTERACTIVE" -eq 0 ]; then
    GITHUB_TOKEN=$(ask_secret "GitHub Token（可选，留空也能用，只是 API 限额低）" "")
  fi

  local count=${#SEL_PLUGIN[@]}
  ok "已选择 ${count} 个插件（含基础层）"
}

# -----------------------------------------------------------------------------
# 选项
# -----------------------------------------------------------------------------
select_general() {
  title "第 1 步 / 输入安装目录"
  msg "当前是 root 用户。所有配置、数据、备份都会放在你输入的目录里。"
  INSTALL_DIR=$(ask "请输入安装目录（直接回车用默认）" "$INSTALL_DIR")
  INSTALL_DIR="${INSTALL_DIR/#\~/$HOME}"
  if [ -z "$INSTALL_DIR" ] || [ "$INSTALL_DIR" = "/" ]; then
    die "安装目录不能为空，也不能是根目录 /。请重新运行并输入一个子目录。"
  fi
  case "$INSTALL_DIR" in
    /*) ;;
    *) INSTALL_DIR="$PWD/$INSTALL_DIR" ;;
  esac

  while :; do
    KOISHI_PORT=$(ask "Koishi 控制台端口" "$KOISHI_PORT")
    if [[ "$KOISHI_PORT" =~ ^[0-9]+$ ]] && [ "$KOISHI_PORT" -ge 1 ] && [ "$KOISHI_PORT" -le 65535 ]; then
      break
    fi
    warn "端口必须是 1-65535 的数字。"
    [ "$NON_INTERACTIVE" -eq 1 ] && die "非交互模式下端口无效：$KOISHI_PORT"
  done

  TZ_NAME=$(ask "时区（影响定时任务和日志时间）" "$TZ_NAME")
  if command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | grep -q ":${KOISHI_PORT} "; then
    warn "端口 ${KOISHI_PORT} 似乎已被占用；如果启动失败，请换一个端口。"
  fi
}

select_database() {
  title "第 2 步 / 选数据库"
  dim "SQLite 最省事，单机/小群够用；PostgreSQL 适合多平台、多人长期使用。"
  choose_one "数据库类型" 1 \
    "SQLite（推荐，零额外容器，数据在 data/koishi.db）" \
    "PostgreSQL 容器（自动起一个 postgres:16，适合长期使用）" \
    "外部 PostgreSQL（你已经有数据库）" \
    "外部 MySQL / MariaDB（你已经有数据库）"
  case "$CHOICE" in
    1) DB_KIND="sqlite"; add_plugin "database-sqlite" ;;
    2)
      DB_KIND="postgres"; PG_CONTAINER=1; add_plugin "database-postgres"
      PG_DB=$(ask "PostgreSQL 数据库名" "koishi")
      PG_USER=$(ask "PostgreSQL 用户名" "koishi")
      PG_PASSWORD=$(ask_secret "PostgreSQL 密码（留空自动生成）" "$(gen_secret)")
      ;;
    3)
      DB_KIND="postgres"; add_plugin "database-postgres"
      PG_HOST=$(ask "PostgreSQL 主机" "127.0.0.1")
      PG_PORT=$(ask "PostgreSQL 端口" "5432")
      PG_DB=$(ask "PostgreSQL 数据库名" "koishi")
      PG_USER=$(ask "PostgreSQL 用户名" "koishi")
      PG_PASSWORD=$(ask_secret "PostgreSQL 密码" "")
      ;;
    4)
      DB_KIND="mysql"; add_plugin "database-mysql"
      MYSQL_HOST=$(ask "MySQL 主机" "127.0.0.1")
      MYSQL_PORT=$(ask "MySQL 端口" "3306")
      MYSQL_DB=$(ask "MySQL 数据库名" "koishi")
      MYSQL_USER=$(ask "MySQL 用户名" "koishi")
      MYSQL_PASSWORD=$(ask_secret "MySQL 密码" "")
      ;;
  esac
  ok "数据库方案：$DB_KIND"
}

select_containers() {
  title "第 3 步 / 选配套容器"
  dim "都不是必须的。NapCat 用来接 QQ；Caddy 用来给控制台加 HTTPS 域名。"
  choose_multi "要额外启动哪些容器（可多选，0=都不装）" "0" \
    "Redis 7：给需要缓存的插件用（Koishi 本体不强制）" \
    "NapCat：QQ OneBot 协议端，扫码登录 QQ 后接 Koishi" \
    "Caddy：自动 HTTPS 反向代理，需要域名和 80/443 端口"

  local idx
  for idx in "${MULTI_INDEXES[@]}"; do
    case "$idx" in
      1)
        REDIS_CONTAINER=1
        REDIS_PASSWORD=$(ask_secret "Redis 密码（留空自动生成）" "$(gen_secret)")
        ;;
      2)
        NAPCAT=1
        NAPCAT_QQ=$(ask "要登录的 QQ 号（可留空，之后在 WebUI 扫码）" "")
        NAPCAT_WEBUI_TOKEN=$(ask_secret "NapCat WebUI 访问 Token（留空自动生成）" "$(gen_secret)")
        ;;
      3)
        CADDY=1
        while :; do
          DOMAIN=$(strip_scheme "$(ask "域名（如 bot.example.com；留空则只用 80 端口）" "")")
          if [ -z "$DOMAIN" ]; then
            DOMAIN=":80"; break
          fi
          if is_domain "$DOMAIN"; then break; fi
          warn "域名格式不对：$DOMAIN"
          [ "$NON_INTERACTIVE" -eq 1 ] && break
        done
        if [ "$DOMAIN" != ":80" ]; then
          ACME_EMAIL=$(ask "Let's Encrypt 通知邮箱（可留空）" "")
          if command -v ss >/dev/null 2>&1; then
            ss -ltn 2>/dev/null | grep -q ':80 ' && warn "80 端口已被占用，Caddy 可能起不来。"
            ss -ltn 2>/dev/null | grep -q ':443 ' && warn "443 端口已被占用，Caddy 可能起不来。"
          fi
        fi
        ;;
    esac
  done

  if [ "$NAPCAT" -eq 1 ]; then
    ok "NapCat 已选：WebUI 只绑定 127.0.0.1:6099，请用 SSH 隧道访问，避免管理面暴露。"
  fi
  if [ "$CADDY" -eq 1 ]; then
    ok "Caddy 已选：站点地址 ${DOMAIN}，Koishi 容器名 koishi:5140。"
  fi
}

select_platforms() {
  title "第 5 步 / 选聊天平台"
  dim "可多选。选完会逐个问凭据，并打印注册/登录步骤。没有平台也能先装，之后在控制台加。"
  local default="0"
  [ "$NAPCAT" -eq 1 ] && default="1"
  choose_multi "要接入哪些平台（可多选，0=暂不接）" "$default" \
    "QQ（NapCat / OneBot 11）：需要一个小号扫码登录" \
    "QQ 官方机器人：q.qq.com 创建，正规接口但有沙箱/权限限制" \
    "Telegram：@BotFather 创建，海外平台" \
    "Discord：开发者后台创建 Bot，需要 Message Content Intent" \
    "KOOK：开发者平台创建应用，国内可用" \
    "飞书 / Lark：企业自建应用，需要公网 HTTPS 回调" \
    "Satori：接你已有的 Satori 协议端"

  local idx
  for idx in "${MULTI_INDEXES[@]}"; do
    case "$idx" in
      1) PLATFORM_ONEBOT=1 ;;
      2) PLATFORM_QQ=1 ;;
      3) PLATFORM_TELEGRAM=1 ;;
      4) PLATFORM_DISCORD=1 ;;
      5) PLATFORM_KOOK=1 ;;
      6) PLATFORM_LARK=1 ;;
      7) PLATFORM_SATORI=1 ;;
    esac
  done

  if [ "$PLATFORM_ONEBOT" -eq 1 ] && [ "$NAPCAT" -eq 0 ]; then
    if confirm "你选了 OneBot 但没装 NapCat。要现在加一个 NapCat 容器吗？" "y"; then
      NAPCAT=1
      NAPCAT_QQ=$(ask "要登录的 QQ 号（可留空，之后扫码）" "")
      NAPCAT_WEBUI_TOKEN=$(ask_secret "NapCat WebUI Token（留空自动生成）" "$(gen_secret)")
    fi
  fi

  if [ "$PLATFORM_ONEBOT" -eq 1 ]; then
    add_plugin "adapter-onebot"
    msg ""
    msg "${C_BOLD}QQ / NapCat 接入说明${C_RESET}"
    msg "  1. 准备一个不重要的 QQ 小号（协议端有风控风险，别用主号）。"
    msg "  2. 装完后打开 NapCat WebUI（脚本会打印 SSH 隧道和带 token 的地址）。"
    msg "  3. 在 WebUI 里扫码登录 QQ，进入「网络配置」，启用 WebSocket 服务端，端口 3001。"
    msg "  4. 本脚本生成 endpoint=ws://napcat:3001；如果 NapCat 在另一台机器，改成实际地址。"
    msg "  5. 如果 NapCat 设置了 WS Token，把它填到下面的 OneBot Token；没有就留空。"
    ONEBOT_SELF_ID=$(ask "机器人 QQ 号（selfId，必须字符串）" "$NAPCAT_QQ")
    if [ "$NAPCAT" -eq 1 ]; then
      ONEBOT_ENDPOINT=$(ask "OneBot WebSocket 地址" "ws://napcat:3001")
    else
      ONEBOT_ENDPOINT=$(ask "OneBot WebSocket 地址" "ws://host.docker.internal:3001")
    fi
    ONEBOT_TOKEN=$(ask_secret "OneBot Token（没有就留空）" "")
    press_enter
  fi

  if [ "$PLATFORM_QQ" -eq 1 ]; then
    add_plugin "adapter-qq"
    msg ""
    msg "${C_BOLD}QQ 官方机器人接入说明${C_RESET}"
    msg "  1. 打开 https://q.qq.com ，用 QQ 登录，进入「机器人管理后台」。"
    msg "  2. 创建机器人，在「开发设置」拿三项：id、token、key（也就是 secret）。"
    msg "  3. 先保持沙箱模式，把机器人拉到沙箱群/频道测试；通过后再关沙箱。"
    msg "  4. 官方机器人不能像个人号那样随意进群，能用的场景以平台审核为准。"
    QQ_ID=$(ask "机器人 id" "")
    QQ_KEY=$(ask_secret "机器人 key / secret" "")
    QQ_TOKEN=$(ask_secret "机器人 token" "")
    if confirm "是否保持沙箱模式（sandbox=true）？" "y"; then QQ_SANDBOX="true"; else QQ_SANDBOX="false"; fi
    press_enter
  fi

  if [ "$PLATFORM_TELEGRAM" -eq 1 ]; then
    add_plugin "adapter-telegram"
    msg ""
    msg "${C_BOLD}Telegram 接入说明${C_RESET}"
    msg "  1. 在 Telegram 里找 @BotFather，发送 /newbot，按提示起名。"
    msg "  2. BotFather 返回的 HTTP API Token 就是下面的 token。"
    msg "  3. 要把机器人拉进群，并在 @BotFather 用 /setprivacy 关闭隐私模式，否则群里读不到普通消息。"
    msg "  4. 国内服务器可能需要给容器配代理，否则连不上 api.telegram.org。"
    TELEGRAM_TOKEN=$(ask_secret "Telegram Bot Token" "")
    press_enter
  fi

  if [ "$PLATFORM_DISCORD" -eq 1 ]; then
    add_plugin "adapter-discord"
    msg ""
    msg "${C_BOLD}Discord 接入说明${C_RESET}"
    msg "  1. 打开 https://discord.com/developers/applications ，登录后 New Application。"
    msg "  2. 左侧 Bot 页创建 Bot，复制 Token（只显示一次，别泄露）。"
    msg "  3. 同一页打开 MESSAGE CONTENT INTENT，否则机器人读不到消息内容。"
    msg "  4. OAuth2 -> URL Generator，勾选 bot + applications.commands，生成邀请链接把 Bot 拉进服务器。"
    DISCORD_TOKEN=$(ask_secret "Discord Bot Token" "")
    press_enter
  fi

  if [ "$PLATFORM_KOOK" -eq 1 ]; then
    add_plugin "adapter-kook"
    msg ""
    msg "${C_BOLD}KOOK 接入说明${C_RESET}"
    msg "  1. 打开 https://developer.kookapp.cn ，登录后创建应用。"
    msg "  2. 在应用详情里复制 Bot Token。"
    msg "  3. 用「机器人邀请链接」把 Bot 拉进你的服务器，确认有发言权限。"
    KOOK_TOKEN=$(ask_secret "KOOK Bot Token" "")
    press_enter
  fi

  if [ "$PLATFORM_LARK" -eq 1 ]; then
    add_plugin "adapter-lark"
    msg ""
    msg "${C_BOLD}飞书 / Lark 接入说明${C_RESET}"
    msg "  1. 打开 https://open.feishu.cn/app ，创建「企业自建应用」。"
    msg "  2. 「凭证与基础信息」拿 App ID、App Secret。"
    msg "  3. 「事件订阅」拿 Encrypt Key、Verification Token，并添加事件 im.message.receive_v1。"
    msg "  4. 开启机器人能力，申请 im:message、im:resource 权限，然后发布应用。"
    msg "  5. 事件订阅请求地址填 https://你的域名/feishu；没有公网 HTTPS 回调，飞书收不到消息。"
    LARK_APP_ID=$(ask "App ID" "")
    LARK_APP_SECRET=$(ask_secret "App Secret" "")
    LARK_ENCRYPT_KEY=$(ask_secret "Encrypt Key（可留空）" "")
    LARK_VERIFICATION_TOKEN=$(ask_secret "Verification Token（可留空）" "")
    if [ "$CADDY" -eq 1 ] && [ "$DOMAIN" != ":80" ]; then
      LARK_SELF_URL="https://${DOMAIN}"
    else
      LARK_SELF_URL=$(ask "Koishi 公网 HTTPS 地址（如 https://bot.example.com，没有就留空）" "")
    fi
    press_enter
  fi

  if [ "$PLATFORM_SATORI" -eq 1 ]; then
    add_plugin "adapter-satori"
    msg ""
    msg "${C_BOLD}Satori 接入说明${C_RESET}"
    msg "  Satori 是协议标准，不是账号平台。你需要先有一个 Satori 服务端（如 Chronocat、其它实现）。"
    msg "  填服务端提供的 WebSocket 地址和 token；没有 token 就留空。"
    SATORI_ENDPOINT=$(ask "Satori WebSocket 地址" "ws://host.docker.internal:5500")
    SATORI_TOKEN=$(ask_secret "Satori Token（没有就留空）" "")
    press_enter
  fi

  local pcount=0
  for v in "$PLATFORM_ONEBOT" "$PLATFORM_QQ" "$PLATFORM_TELEGRAM" "$PLATFORM_DISCORD" "$PLATFORM_KOOK" "$PLATFORM_LARK" "$PLATFORM_SATORI"; do
    [ "$v" -eq 1 ] && pcount=$((pcount+1))
  done
  ok "已选择 ${pcount} 个平台"
}

# -----------------------------------------------------------------------------
# Docker 环境
# -----------------------------------------------------------------------------
run_root() {
  if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

install_docker() {
  title "安装 Docker"
  warn "未检测到 Docker，将使用官方脚本安装。需要 root/sudo 和网络。"
  if [ "$NON_INTERACTIVE" -eq 0 ] && ! confirm "现在安装 Docker？" "y"; then
    die "没有 Docker 无法继续。可先手动安装后重跑。"
  fi
  local tmp="/tmp/get-docker-${APP_NAME}.sh"
  curl -fsSL https://get.docker.com -o "$tmp" || die "下载 Docker 安装脚本失败，请检查网络。"
  run_root sh "$tmp" || die "Docker 安装失败。"
  rm -f "$tmp"
  if command -v systemctl >/dev/null 2>&1; then
    run_root systemctl enable --now docker >/dev/null 2>&1 || true
  fi
  if [ "$(id -u)" -ne 0 ]; then
    local target_user="${SUDO_USER:-$USER}"
    run_root usermod -aG docker "$target_user" >/dev/null 2>&1 || true
    warn "已把 ${target_user} 加入 docker 组，但当前会话不会立即生效；本次安装会用 sudo docker。重新登录后可以去掉 sudo。"
    DOCKER=(sudo docker)
  else
    DOCKER=(docker)
  fi
}

ensure_docker() {
  if [ "$SKIP_DOCKER" -eq 1 ]; then
    warn "已跳过 Docker 检查（--skip-docker）。只生成配置，不装机。"
    DRY_RUN=1
    return 0
  fi

  if ! command -v docker >/dev/null 2>&1; then
    if [ "$DRY_RUN" -eq 1 ]; then
      warn "干跑模式：未安装 Docker，跳过安装，只生成并校验配置。"
      return 0
    fi
    install_docker
  fi

  if docker info >/dev/null 2>&1; then
    DOCKER=(docker)
  elif sudo -n docker info >/dev/null 2>&1; then
    DOCKER=(sudo docker)
    warn "当前用户没有 docker 组权限，本次使用 sudo docker。"
  else
    if [ "$(id -u)" -eq 0 ]; then
      DOCKER=(docker)
    else
      DOCKER=(sudo docker)
      warn "将使用 sudo docker；如果提示输入密码，属正常。"
    fi
  fi

  if "${DOCKER[@]}" compose version >/dev/null 2>&1; then
    COMPOSE=("${DOCKER[@]}" compose)
  elif command -v docker-compose >/dev/null 2>&1; then
    COMPOSE=(docker-compose)
    warn "使用旧版 docker-compose；建议升级到 Docker Compose v2。"
  else
    warn "缺少 Docker Compose，尝试安装 compose 插件。"
    if [ "$DRY_RUN" -eq 1 ]; then
      return 0
    fi
    if command -v apt-get >/dev/null 2>&1; then
      run_root apt-get update -y >/dev/null 2>&1 || true
      run_root apt-get install -y docker-compose-plugin >/dev/null 2>&1 || true
    fi
    if "${DOCKER[@]}" compose version >/dev/null 2>&1; then
      COMPOSE=("${DOCKER[@]}" compose)
    else
      local arch
      case "$(uname -m)" in
        x86_64|amd64) arch="x86_64" ;;
        aarch64|arm64) arch="aarch64" ;;
        *) die "不支持的架构：$(uname -m)" ;;
      esac
      run_root mkdir -p /usr/local/lib/docker/cli-plugins
      run_root curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-${arch}" -o /usr/local/lib/docker/cli-plugins/docker-compose || die "下载 Docker Compose 失败。"
      run_root chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
      COMPOSE=("${DOCKER[@]}" compose)
    fi
  fi

  if [ "$DRY_RUN" -eq 0 ] && ! "${COMPOSE[@]}" version >/dev/null 2>&1; then
    die "Docker Compose 不可用，请手动安装后重跑。"
  fi
  ok "Docker / Compose 就绪：$("${COMPOSE[@]}" version --short 2>/dev/null || echo unknown)"
}

# -----------------------------------------------------------------------------
# 生成文件
# -----------------------------------------------------------------------------
backup_existing() {
  mkdir -p "$INSTALL_DIR"
  if [ -f "$INSTALL_DIR/koishi.yml" ] || [ -f "$INSTALL_DIR/docker-compose.yml" ]; then
    if [ "$NON_INTERACTIVE" -eq 0 ] && ! confirm "目录里已有部署文件，是否备份后覆盖？" "y"; then
      die "用户取消。请换一个安装目录。"
    fi
    local bdir
    bdir="$INSTALL_DIR/backups/$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$bdir"
    for f in koishi.yml docker-compose.yml Dockerfile package.json Caddyfile .env .dockerignore; do
      [ -e "$INSTALL_DIR/$f" ] && cp -a "$INSTALL_DIR/$f" "$bdir/" || true
    done
    ok "旧配置已备份到 $bdir（data/ 未动）"
  fi
  mkdir -p "$INSTALL_DIR/data" "$INSTALL_DIR/data/assets"
  chmod 700 "$INSTALL_DIR" 2>/dev/null || true
}

write_dotenv() {
  local f="$INSTALL_DIR/.env"
  umask 077
  {
    cat <<EOF
# ============================================================
# koishi-oneclick 环境变量（含密码，禁止提交到 Git）
# 生成时间：$(date '+%Y-%m-%d %H:%M:%S')
# 修改后重启：cd "$INSTALL_DIR" && ${COMPOSE[*]} up -d
# ============================================================
KOISHI_PORT=${KOISHI_PORT}
KOISHI_BIND=${KOISHI_BIND}
TZ=${TZ_NAME}

# PostgreSQL（仅 DB_KIND=postgres 且使用容器时有效）
POSTGRES_DB=${PG_DB}
POSTGRES_USER=${PG_USER}
POSTGRES_PASSWORD=${PG_PASSWORD}

# Redis（可选容器；Koishi 本体不强制使用）
REDIS_PASSWORD=${REDIS_PASSWORD}

# NapCat WebUI 访问令牌。WebUI 只绑定 127.0.0.1，请走 SSH 隧道。
NAPCAT_WEBUI_TOKEN=${NAPCAT_WEBUI_TOKEN}

# Caddy 自动 HTTPS
KOISHI_DOMAIN=${DOMAIN}
ACME_EMAIL=${ACME_EMAIL}
EOF
  } > "$f"
  chmod 600 "$f"
}

plugin_notes() {
  # 输出“装好后去哪里配置”的操作提示；会写在插件条目前面，方便直接照着做。
  case "$1" in
    console) echo "  操作：浏览器打开 http://服务器IP:${KOISHI_PORT}/，首次进入按页面提示初始化管理员。" ;;
    market) echo "  操作：控制台左侧「插件市场」搜索插件、点安装；装完在「插件配置」启用。" ;;
    group-welcome) echo "  操作：控制台 → group-welcome，填欢迎文案/图片；触发事件选 group-member-added。" ;;
    group-verification) echo "  操作：控制台 → group-verification，设置验证方式（按钮/算术/邀请码），再在群里发验证指令。" ;;
    anti-repeat) echo "  操作：控制台 → anti-repeat，设置触发次数和惩罚方式（撤回/禁言）。" ;;
    keyword-reply) echo "  操作：控制台 → keyword-reply，添加「关键词 → 回复」；支持正则的版本按插件说明填。" ;;
    group-manage) echo "  操作：先给机器人群管理员；控制台里按需开启改群名、设管理员、清理成员等子功能。" ;;
    mute) echo "  操作：群内发「禁言 @某人 10」测试；命令名以控制台显示的为准。" ;;
    batchkick) echo "  操作：先在控制台设置白名单/保护对象，再执行批量踢人，避免误踢。" ;;
    group-notice) echo "  操作：控制台填公告内容/定时规则；确认机器人是群管理员才能发公告。" ;;
    chatluna) echo "  操作：控制台 → chatluna，先在「模型平台」添加 API Key，再选默认模型；不要在这里硬编码密钥。" ;;
    chatluna-openai-adapter) echo "  操作：在 chatluna 的模型平台选 OpenAI，填 BaseURL/Key/模型名；兼容接口把 BaseURL 换成 /v1 地址。" ;;
    chatluna-deepseek-adapter) echo "  操作：在 chatluna 模型平台选 DeepSeek，填 API Key；国内服务器一般可直连。" ;;
    chatluna-doubao-adapter) echo "  操作：在 chatluna 模型平台选豆包/火山方舟，填 AK/SK 和模型接入点。" ;;
    chatluna-character) echo "  操作：控制台 → chatluna-character，导入人设卡或手写设定；再在聊天里切换角色。" ;;
    chatluna-long-memory) echo "  操作：依赖数据库；控制台设置记忆条数/摘要模型，群聊越多越要控制上下文长度。" ;;
    chatluna-search-service) echo "  操作：控制台填搜索 API（如 Bing/Serper）的 Key；不填只能靠模型自身知识。" ;;
    openai-api) echo "  操作：控制台设置访问 Token 和默认模型；这是对外提供 API，别把端口裸奔到公网。" ;;
    image-search) echo "  操作：控制台选搜图源；依赖 Puppeteer，先确认截图插件能正常工作。" ;;
    bilibili-notify) echo "  操作：控制台添加 UP 主 UID/直播间号，再选推送目标群；B 站风控时换 Cookie。" ;;
    bilibili-videolink-analysis) echo "  操作：默认解析群里的 B 站链接；控制台可开关卡片样式、是否下载视频。" ;;
    rss) echo "  操作：控制台添加 RSS/Atom URL 和推送目标；支持定时抓取，别把间隔设太短。" ;;
    github) echo "  操作：控制台添加 owner/repo 和要推送的事件（push/issue/pr/release）。" ;;
    music-link) echo "  操作：控制台选音源；QQ/网易云等音源可能需要 Cookie，按插件提示填。" ;;
    pixiv) echo "  操作：控制台填 Pixiv Cookie（可选）；R18 内容需要在插件里单独开启并遵守群规。" ;;
    meme) echo "  操作：群内发「表情包列表」查看可用模板；控制台可导入自定义模板。" ;;
    weather) echo "  操作：群内发「天气 成都」测试；控制台可设默认城市和 API 源。" ;;
    signin) echo "  操作：依赖数据库；群内发「签到」测试，控制台可设金币/连续签到奖励。" ;;
    economy) echo "  操作：依赖数据库；先初始化货币名称，再开转账/商店；别和经济类插件重复装。" ;;
    puppeteer) echo "  操作：镜像已装 Chromium；控制台测试截图。首次构建会下载较多系统包，耐心等。" ;;
    canvas) echo "  操作：镜像已装绘图库；若插件报 so 文件缺失，看 docker compose logs 里的库名再补。" ;;
    cron) echo "  操作：控制台添加 cron 表达式和要执行的指令；时区已在容器里设为 ${TZ_NAME}。" ;;
    translate) echo "  操作：控制台选翻译源（百度/有道等）并填 Key；回复或引用消息即可翻译。" ;;
    tts) echo "  操作：控制台配置 TTS 服务地址/Key；没有服务时插件不会发声。" ;;
    monitor) echo "  操作：控制台看资源曲线；告警阈值按服务器配置设置，别设太敏感。" ;;
    forward) echo "  操作：控制台添加转发规则（来源群 → 目标群）；先小范围测试避免刷屏。" ;;
    broadcast) echo "  操作：控制台选目标群/频道，发广播前先用一个小群测试。" ;;
    chess|cchess) echo "  操作：群内发「象棋」开始对局；控制台可设超时和棋盘渲染方式。" ;;
    guess-number|wordle-game|undercover-game|game-mini) echo "  操作：群内发插件对应指令开始游戏；控制台可设每日次数和奖励。" ;;
  esac
}

emit_plugin() {
  local key="$1"
  local pkg="${PKG_OF[$key]}" desc="${DESC_OF[$key]}" group="${GROUP_OF[$key]}" cfg="${CFG_OF[$key]}"
  printf '  # [%s] %s\n' "$group" "$desc"
  plugin_notes "$key" | while IFS= read -r note; do [ -n "$note" ] && printf '  # %s\n' "$note"; done
  case "$cfg" in
    none) printf '  %s: {}\n' "$key" ;;
    assets)
      printf '  %s:\n' "$key"
      printf '    # 资源保存在 data/assets，随 data/ 一起备份\n'
      printf '    path: %s\n' "$(yaml_q "data/assets")"
      ;;
    database-sqlite)
      printf '  %s:\n' "$key"
      printf '    # SQLite 单文件数据库；备份 data/koishi.db 即可\n'
      printf '    path: %s\n' "$(yaml_q "data/koishi.db")"
      ;;
    database-postgres)
      printf '  %s:\n' "$key"
      printf '    # PostgreSQL 连接信息。容器方案 host 用服务名 postgres；外部方案改成你的地址\n'
      printf '    host: %s\n' "$(yaml_q "$PG_HOST")"
      printf '    port: %s\n' "$PG_PORT"
      printf '    username: %s\n' "$(yaml_q "$PG_USER")"
      printf '    password: %s\n' "$(yaml_q "$PG_PASSWORD")"
      printf '    database: %s\n' "$(yaml_q "$PG_DB")"
      ;;
    database-mysql)
      printf '  %s:\n' "$key"
      printf '    # MySQL 连接信息；库要先建好，用户要有读写权限\n'
      printf '    host: %s\n' "$(yaml_q "$MYSQL_HOST")"
      printf '    port: %s\n' "$MYSQL_PORT"
      printf '    username: %s\n' "$(yaml_q "$MYSQL_USER")"
      printf '    password: %s\n' "$(yaml_q "$MYSQL_PASSWORD")"
      printf '    database: %s\n' "$(yaml_q "$MYSQL_DB")"
      ;;
    adapter-onebot)
      printf '  %s:\n' "$key"
      printf '    # Koishi 主动连接 NapCat 的 WebSocket 服务（正向 WS）\n'
      printf '    # selfId 必须是字符串，写机器人 QQ 号\n'
      printf '    protocol: ws\n'
      printf '    selfId: %s\n' "$(yaml_q "$ONEBOT_SELF_ID")"
      printf '    endpoint: %s\n' "$(yaml_q "$ONEBOT_ENDPOINT")"
      printf '    # NapCat 网络配置里的 Token；没有设置就留空\n'
      printf '    token: %s\n' "$(yaml_q "$ONEBOT_TOKEN")"
      ;;
    adapter-qq)
      printf '  %s:\n' "$key"
      printf '    # QQ 开放平台「开发设置」里的三项：id / key(secret) / token\n'
      printf '    id: %s\n' "$(yaml_q "$QQ_ID")"
      printf '    key: %s\n' "$(yaml_q "$QQ_KEY")"
      printf '    token: %s\n' "$(yaml_q "$QQ_TOKEN")"
      printf '    # private=私域机器人；public=公域机器人。拿不准先用 private\n'
      printf '    type: private\n'
      printf '    # true=沙箱环境，只有沙箱群能用；审核通过后再改 false\n'
      printf '    sandbox: %s\n' "$QQ_SANDBOX"
      ;;
    adapter-telegram)
      printf '  %s:\n' "$key"
      printf '    # @BotFather 的 HTTP API Token；群聊需关闭 privacy mode\n'
      printf '    token: %s\n' "$(yaml_q "$TELEGRAM_TOKEN")"
      ;;
    adapter-discord)
      printf '  %s:\n' "$key"
      printf '    # Discord 开发者后台 Bot 页的 Token；需开启 MESSAGE CONTENT INTENT\n'
      printf '    token: %s\n' "$(yaml_q "$DISCORD_TOKEN")"
      ;;
    adapter-kook)
      printf '  %s:\n' "$key"
      printf '    # KOOK 开发者平台应用详情里的 Bot Token；记得把 Bot 邀请进服务器\n'
      printf '    token: %s\n' "$(yaml_q "$KOOK_TOKEN")"
      ;;
    adapter-lark)
      printf '  %s:\n' "$key"
      printf '    # 飞书开放平台凭证；事件订阅回调地址填 https://域名/feishu\n'
      printf '    appId: %s\n' "$(yaml_q "$LARK_APP_ID")"
      printf '    appSecret: %s\n' "$(yaml_q "$LARK_APP_SECRET")"
      printf '    encryptKey: %s\n' "$(yaml_q "$LARK_ENCRYPT_KEY")"
      printf '    verificationToken: %s\n' "$(yaml_q "$LARK_VERIFICATION_TOKEN")"
      printf '    path: %s\n' "$(yaml_q "/feishu")"
      if [ -n "$LARK_SELF_URL" ]; then
        printf '    # 公网 HTTPS 地址，用于生成回调 URL\n'
        printf '    selfUrl: %s\n' "$(yaml_q "$LARK_SELF_URL")"
      fi
      ;;
    adapter-satori)
      printf '  %s:\n' "$key"
      printf '    # 已有 Satori 服务端的 WebSocket 地址和 token\n'
      printf '    endpoint: %s\n' "$(yaml_q "$SATORI_ENDPOINT")"
      printf '    token: %s\n' "$(yaml_q "$SATORI_TOKEN")"
      ;;
    github)
      printf '  %s:\n' "$key"
      printf '    # 可选：填 GitHub Token 提高 API 限额；留空也能拉公开动态\n'
      printf '    token: %s\n' "$(yaml_q "$GITHUB_TOKEN")"
      ;;
    *)
      printf '  %s: {}\n' "$key"
      ;;
  esac
}

write_koishi_yml() {
  local f="$INSTALL_DIR/koishi.yml" key
  umask 077
  {
    cat <<EOF
# =============================================================================
# Koishi 配置（koishi-oneclick 自动生成）
# 生成时间：$(date '+%Y-%m-%d %H:%M:%S')
#
# 怎么改：
#   1. 推荐打开控制台「插件配置」可视化修改；保存后自动重载。
#   2. 也可以直接改本文件，然后执行：
#        cd "$INSTALL_DIR" && ${COMPOSE[*]} restart koishi
#   3. 本文件含机器人 Token，权限已设为 600，请不要提交到公开仓库。
#
# 插件 key 规则：
#   console 会加载 @koishijs/plugin-console 或 koishi-plugin-console，
#   所以下面只写短名，不写完整包名。
# =============================================================================

# 控制台/HTTP 服务端口。改了这里也要改 .env 的 KOISHI_PORT 和 compose 映射。
EOF

    if [ "$CADDY" -eq 1 ] && [ "$DOMAIN" != ":80" ]; then
      cat <<EOF
# 让插件知道自己的公网地址；飞书回调、邀请链接会用到
selfUrl: "https://${DOMAIN}"
EOF
    fi

    cat <<EOF
plugins:
  server:
    port: ${KOISHI_PORT}
EOF

    for key in "${PLUGIN_ORDER[@]}"; do
      # server 已在上面单独生成，避免 YAML 重复 key
      [ "$key" = "server" ] && continue
      if [ -n "${SEL_PLUGIN[$key]:-}" ]; then
        emit_plugin "$key"
      fi
    done

    cat <<'EOF'

# 常用排错：
#   docker compose logs -f koishi       # 看 Koishi 日志
#   docker compose logs -f napcat       # 看 QQ 登录/扫码日志
#   docker compose ps                   # 看容器状态
#   docker compose restart koishi       # 改完配置重启
EOF
  } > "$f"
  chmod 600 "$f"
}

write_package_json() {
  local f="$INSTALL_DIR/package.json" key
  umask 077
  {
    cat <<EOF
{
  "name": "koishi-oneclick-bot",
  "version": "1.0.0",
  "private": true,
  "description": "Koishi bot generated by koishi-oneclick",
  "scripts": {
    "start": "koishi start"
  },
  "dependencies": {
EOF
    # koishi 本体
    printf '    "koishi": "^%s"' "$KOISHI_VERSION"
    for key in "${PLUGIN_ORDER[@]}"; do
      if [ -n "${SEL_PLUGIN[$key]:-}" ]; then
        printf ',\n    "%s": "^%s"' "${PKG_OF[$key]}" "${VER_OF[$key]}"
      fi
    done
    cat <<'EOF'

  }
}
EOF
  } > "$f"
  chmod 600 "$f"
}

write_dockerfile() {
  local f="$INSTALL_DIR/Dockerfile" extra_apt="" env_lines="" need_canvas=0 need_puppeteer=0
  [ -n "${SEL_PLUGIN[canvas]:-}" ] && need_canvas=1
  [ -n "${SEL_PLUGIN[puppeteer]:-}" ] && need_puppeteer=1
  if [ "$need_puppeteer" -eq 1 ]; then
    extra_apt+=" chromium fonts-noto-cjk"
    env_lines+=$'ENV PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium\n'
  fi
  if [ "$need_canvas" -eq 1 ]; then
    extra_apt+=" python3 make g++ libcairo2-dev libpango1.0-dev libjpeg62-turbo-dev libgif-dev librsvg2-dev"
  fi

  umask 077
  cat > "$f" <<EOF
# koishi-oneclick 生成的镜像
# 基础镜像：Node 22 + Debian slim（glibc，原生模块兼容性比 alpine 好）
FROM ${KOISHI_IMAGE}

# 国内构建默认走 npmmirror；想用官方源可改成 https://registry.npmjs.org
ARG NPM_REGISTRY=https://registry.npmmirror.com

ENV NODE_ENV=production \\
    TZ=${TZ_NAME} \\
    NPM_CONFIG_REGISTRY=\${NPM_REGISTRY}
${env_lines}
WORKDIR /app

# ca-certificates/git 是插件拉取依赖常用；chromium/绘图库只在勾选对应插件时安装
RUN apt-get update \\
 && apt-get install -y --no-install-recommends ca-certificates git tzdata${extra_apt} \\
 && rm -rf /var/lib/apt/lists/*

# 先装依赖再拷配置，利用 Docker 层缓存；改插件配置不用重新装 npm 包
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund --legacy-peer-deps

COPY koishi.yml ./
RUN mkdir -p /app/data

EXPOSE 5140
CMD ["npm", "start"]
EOF
  chmod 600 "$f"
}

write_dockerignore() {
  cat > "$INSTALL_DIR/.dockerignore" <<'EOF'
node_modules
data
backups
.env
*.log
.git
.gitignore
EOF
}

write_caddyfile() {
  [ "$CADDY" -eq 1 ] || return 0
  local f="$INSTALL_DIR/Caddyfile"
  {
    if [ -n "$ACME_EMAIL" ]; then
      cat <<EOF
{
  email ${ACME_EMAIL}
}
EOF
    fi
    cat <<EOF
# Caddy 自动申请 HTTPS 证书；:80 表示只开 HTTP
${DOMAIN} {
  encode zstd gzip
  reverse_proxy koishi:5140
}
EOF
  } > "$f"
  chmod 600 "$f"
}

write_compose() {
  local f="$INSTALL_DIR/docker-compose.yml" depends="" extra_hosts=""
  if [ "$PG_CONTAINER" -eq 1 ]; then
    depends+="      postgres:
        condition: service_healthy
"
  fi
  if [ "$REDIS_CONTAINER" -eq 1 ]; then
    depends+="      redis:
        condition: service_healthy
"
  fi
  if [ "$NAPCAT" -eq 1 ]; then
    depends+="      napcat:
        condition: service_started
"
  fi
  extra_hosts='      - "host.docker.internal:host-gateway"'

  umask 077
  {
    cat <<EOF
# =============================================================================
# koishi-oneclick 生成的 Docker Compose
# 启停：${COMPOSE[*]} up -d / down / restart koishi
# 日志：${COMPOSE[*]} logs -f koishi
# 数据：./data 目录；备份整个目录即可迁移
# =============================================================================

name: koishi-oneclick

services:
  koishi:
    build:
      context: .
      dockerfile: Dockerfile
    image: koishi-oneclick:local
    container_name: koishi
    restart: unless-stopped
    env_file:
      - .env
    ports:
      # 0.0.0.0 表示公网可访问；只想本机访问改成 127.0.0.1
      - "\${KOISHI_BIND:-0.0.0.0}:\${KOISHI_PORT:-5140}:5140"
    volumes:
      # 配置单独挂载，控制台改配置能持久化
      - ./koishi.yml:/app/koishi.yml
      # 数据库、资源、日志都放这里
      - ./data:/app/data
    environment:
      TZ: \${TZ:-Asia/Shanghai}
    # 让容器能访问宿主机上的 OneBot/Satori（Linux 需要 host-gateway）
    extra_hosts:
${extra_hosts}
    healthcheck:
      test: ["CMD", "node", "-e", "fetch('http://127.0.0.1:5140').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
      interval: 15s
      timeout: 5s
      retries: 10
      start_period: 45s
EOF

    if [ -n "$depends" ]; then
      printf '    depends_on:\n%s' "$depends" >> "$f"
    fi

    cat >> "$f" <<'EOF'

EOF

    if [ "$PG_CONTAINER" -eq 1 ]; then
      cat >> "$f" <<EOF
  # PostgreSQL：长期使用推荐；数据在 ./data/postgres
  postgres:
    image: postgres:16-alpine
    container_name: koishi-postgres
    restart: unless-stopped
    environment:
      POSTGRES_DB: \${POSTGRES_DB:-koishi}
      POSTGRES_USER: \${POSTGRES_USER:-koishi}
      POSTGRES_PASSWORD: \${POSTGRES_PASSWORD}
      TZ: \${TZ:-Asia/Shanghai}
    volumes:
      - ./data/postgres:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U \${POSTGRES_USER:-koishi} -d \${POSTGRES_DB:-koishi}"]
      interval: 10s
      timeout: 5s
      retries: 10

EOF
    fi

    if [ "$REDIS_CONTAINER" -eq 1 ]; then
      cat >> "$f" <<'EOF'
  # Redis：可选，给需要缓存的插件；数据在 ./data/redis
  redis:
    image: redis:7-alpine
    container_name: koishi-redis
    restart: unless-stopped
    command: ["redis-server", "--appendonly", "yes", "--requirepass", "${REDIS_PASSWORD}"]
    volumes:
      - ./data/redis:/data
    healthcheck:
      test: ["CMD-SHELL", "redis-cli -a \"${REDIS_PASSWORD}\" ping | grep PONG"]
      interval: 10s
      timeout: 5s
      retries: 10

EOF
    fi

    if [ "$NAPCAT" -eq 1 ]; then
      cat >> "$f" <<'EOF'
  # NapCat：QQ OneBot 协议端。首次启动看日志/WebUI 扫码登录。
  # WebUI 只绑定 127.0.0.1，远程请用 SSH 隧道：
  #   ssh -L 6099:127.0.0.1:6099 用户名@服务器
  napcat:
    image: mlikiowa/napcat-docker:latest
    container_name: koishi-napcat
    restart: unless-stopped
    environment:
      MODE: ws
      WEBUI_TOKEN: ${NAPCAT_WEBUI_TOKEN}
      TZ: ${TZ:-Asia/Shanghai}
    ports:
      - "127.0.0.1:6099:6099"
      # 只给同 Docker 网络的 Koishi 用，不暴露到公网
      - "127.0.0.1:3001:3001"
    volumes:
      - ./data/napcat/qq:/app/.config/QQ
      - ./data/napcat/config:/app/napcat/config
      - ./data/napcat/plugins:/app/napcat/plugins

EOF
    fi

    if [ "$CADDY" -eq 1 ]; then
      cat >> "$f" <<'EOF'
  # Caddy：自动 HTTPS 反向代理；证书在 ./data/caddy
  caddy:
    image: caddy:2-alpine
    container_name: koishi-caddy
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
      - "443:443/udp"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./data/caddy/data:/data
      - ./data/caddy/config:/config
    depends_on:
      - koishi

EOF
    fi
  } > "$f"
  chmod 600 "$f"
}

write_project() {
  title "开始生成配置"
  backup_existing
  write_dotenv
  write_koishi_yml
  write_package_json
  write_dockerfile
  write_dockerignore
  write_caddyfile
  write_compose
  ok "已生成：$INSTALL_DIR/{koishi.yml,docker-compose.yml,Dockerfile,package.json,.env}"
}

# -----------------------------------------------------------------------------
# 摘要与安装
# -----------------------------------------------------------------------------
show_summary() {
  local pcount=${#SEL_PLUGIN[@]} cnames=()
  [ "$PG_CONTAINER" -eq 1 ] && cnames+=("PostgreSQL")
  [ "$REDIS_CONTAINER" -eq 1 ] && cnames+=("Redis")
  [ "$NAPCAT" -eq 1 ] && cnames+=("NapCat")
  [ "$CADDY" -eq 1 ] && cnames+=("Caddy")
  local platforms=()
  [ "$PLATFORM_ONEBOT" -eq 1 ] && platforms+=("QQ-OneBot")
  [ "$PLATFORM_QQ" -eq 1 ] && platforms+=("QQ官方")
  [ "$PLATFORM_TELEGRAM" -eq 1 ] && platforms+=("Telegram")
  [ "$PLATFORM_DISCORD" -eq 1 ] && platforms+=("Discord")
  [ "$PLATFORM_KOOK" -eq 1 ] && platforms+=("KOOK")
  [ "$PLATFORM_LARK" -eq 1 ] && platforms+=("飞书")
  [ "$PLATFORM_SATORI" -eq 1 ] && platforms+=("Satori")

  title "安装摘要"
  msg "  安装目录：$INSTALL_DIR"
  msg "  控制台端口：$KOISHI_PORT（绑定 $KOISHI_BIND）"
  msg "  时区：$TZ_NAME"
  msg "  数据库：$DB_KIND"
  msg "  插件数量：$pcount"
  msg "  配套容器：${cnames[*]:-无}"
  msg "  聊天平台：${platforms[*]:-暂不接}"
  if [ "$CADDY" -eq 1 ]; then
    msg "  HTTPS 域名：$DOMAIN"
  fi
  msg ""
  if [ "$DRY_RUN" -eq 1 ]; then
    warn "干跑模式：只生成文件，不构建、不启动容器。"
  else
    msg "  3 秒后自动开始构建镜像并启动；按 Ctrl+C 可取消。"
  fi
}

wait_http() {
  local url="$1" i
  for i in $(seq 1 40); do
    if curl -fsS "$url" >/dev/null 2>&1; then return 0; fi
    sleep 2
  done
  return 1
}

# -----------------------------------------------------------------------------
# 安装后自动校验
# -----------------------------------------------------------------------------
VERIFY_FAIL=0
VERIFY_WARN=0
VERIFY_FAIL_KEYS=()

v_ok()   { printf '  [ OK ] %s\n' "$*"; }
v_warn() { printf '  [注意] %s\n' "$*" >&2; VERIFY_WARN=$((VERIFY_WARN + 1)); }
v_fail() { printf '  [失败] %s\n' "$*" >&2; VERIFY_FAIL=$((VERIFY_FAIL + 1)); VERIFY_FAIL_KEYS+=("$*"); }

check_value() {
  # check_value "名称" "值" "1=必填/0=可选"
  local label="$1" value="$2" required="${3:-1}"
  if [ -n "$value" ]; then
    v_ok "$label 已填写"
  elif [ "$required" -eq 1 ]; then
    v_fail "$label 为空，相关功能不可用"
  else
    v_warn "$label 为空（可选）"
  fi
}

verify_static() {
  title "自动校验：配置完整性"
  local f key cnt pkg
  for f in koishi.yml docker-compose.yml Dockerfile package.json .env; do
    if [ -s "$INSTALL_DIR/$f" ]; then
      v_ok "文件 $f 存在"
    else
      v_fail "文件 $f 缺失或为空"
    fi
  done

  if [ -f "$INSTALL_DIR/koishi.yml" ]; then
    for key in "${!SEL_PLUGIN[@]}"; do
      cnt=$(grep -cE "^  ${key}:" "$INSTALL_DIR/koishi.yml" 2>/dev/null || true)
      if [ "$cnt" -eq 1 ]; then
        v_ok "插件配置 $key"
      else
        v_fail "插件配置 $key 出现 ${cnt:-0} 次（应为 1 次）"
      fi
    done
  fi

  if [ -f "$INSTALL_DIR/package.json" ]; then
    for key in "${!SEL_PLUGIN[@]}"; do
      pkg="${PKG_OF[$key]:-}"
      if grep -Fq "\"$pkg\"" "$INSTALL_DIR/package.json"; then
        v_ok "依赖 $pkg"
      else
        v_fail "依赖 $pkg 未写入 package.json"
      fi
    done
  fi

  if "${COMPOSE[@]}" config >/dev/null 2>&1; then
    v_ok "docker-compose.yml 可解析"
  else
    v_fail "docker-compose.yml 解析失败"
  fi
}

verify_service() {
  # verify_service "显示名" "容器名"
  local label="$1" cname="$2" state health
  if ! "${DOCKER[@]}" inspect "$cname" >/dev/null 2>&1; then
    v_fail "$label 容器不存在（$cname）"
    return 0
  fi
  state=$("${DOCKER[@]}" inspect -f '{{.State.Status}}' "$cname" 2>/dev/null || echo unknown)
  health=$("${DOCKER[@]}" inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$cname" 2>/dev/null || echo unknown)
  if [ "$state" = "running" ]; then
    v_ok "$label 容器运行中"
  else
    v_fail "$label 容器状态=$state（应为 running）"
  fi
  case "$health" in
    healthy) v_ok "$label 健康检查通过" ;;
    starting) v_warn "$label 健康检查还在启动中" ;;
    unhealthy) v_fail "$label 健康检查失败" ;;
    none) ;;
    *) v_warn "$label 健康状态=$health" ;;
  esac
}

verify_runtime() {
  VERIFY_FAIL=0
  VERIFY_WARN=0
  VERIFY_FAIL_KEYS=()
  verify_static

  title "自动校验：容器运行状态"
  verify_service "Koishi" "koishi"
  if [ "$PG_CONTAINER" -eq 1 ]; then verify_service "PostgreSQL" "koishi-postgres"; fi
  if [ "$REDIS_CONTAINER" -eq 1 ]; then verify_service "Redis" "koishi-redis"; fi
  if [ "$NAPCAT" -eq 1 ]; then verify_service "NapCat" "koishi-napcat"; fi
  if [ "$CADDY" -eq 1 ]; then verify_service "Caddy" "koishi-caddy"; fi

  title "自动校验：控制台与配置值"
  if curl -fsS "http://127.0.0.1:${KOISHI_PORT}/" >/dev/null 2>&1; then
    v_ok "Koishi 控制台 HTTP 可访问"
  else
    v_fail "Koishi 控制台 HTTP 不可访问"
  fi

  check_value "Koishi 端口" "$KOISHI_PORT" 1
  if [ "$DB_KIND" = "postgres" ]; then
    check_value "PostgreSQL 主机" "$PG_HOST" 1
    check_value "PostgreSQL 端口" "$PG_PORT" 1
    check_value "PostgreSQL 库名" "$PG_DB" 1
    check_value "PostgreSQL 用户" "$PG_USER" 1
    if [ "$PG_CONTAINER" -eq 1 ]; then
      check_value "PostgreSQL 密码" "$PG_PASSWORD" 1
    else
      check_value "PostgreSQL 密码" "$PG_PASSWORD" 0
    fi
  fi
  if [ "$DB_KIND" = "mysql" ]; then
    check_value "MySQL 主机" "$MYSQL_HOST" 1
    check_value "MySQL 端口" "$MYSQL_PORT" 1
    check_value "MySQL 库名" "$MYSQL_DB" 1
    check_value "MySQL 用户" "$MYSQL_USER" 1
    check_value "MySQL 密码" "$MYSQL_PASSWORD" 0
  fi
  if [ "$REDIS_CONTAINER" -eq 1 ]; then check_value "Redis 密码" "$REDIS_PASSWORD" 1; fi
  if [ "$NAPCAT" -eq 1 ]; then check_value "NapCat WebUI Token" "$NAPCAT_WEBUI_TOKEN" 1; fi
  if [ "$CADDY" -eq 1 ]; then
    check_value "Caddy 域名" "$DOMAIN" 1
    check_value "Caddy ACME 邮箱" "$ACME_EMAIL" 0
  fi

  if [ "$PLATFORM_ONEBOT" -eq 1 ]; then
    check_value "OneBot selfId" "$ONEBOT_SELF_ID" 1
    check_value "OneBot endpoint" "$ONEBOT_ENDPOINT" 1
  fi
  if [ "$PLATFORM_QQ" -eq 1 ]; then
    check_value "QQ 官方 AppID" "$QQ_ID" 1
    check_value "QQ 官方 AppSecret" "$QQ_KEY" 1
    check_value "QQ 官方 Token" "$QQ_TOKEN" 1
  fi
  if [ "$PLATFORM_TELEGRAM" -eq 1 ]; then check_value "Telegram Token" "$TELEGRAM_TOKEN" 1; fi
  if [ "$PLATFORM_DISCORD" -eq 1 ]; then check_value "Discord Token" "$DISCORD_TOKEN" 1; fi
  if [ "$PLATFORM_KOOK" -eq 1 ]; then check_value "KOOK Token" "$KOOK_TOKEN" 1; fi
  if [ "$PLATFORM_LARK" -eq 1 ]; then
    check_value "飞书 App ID" "$LARK_APP_ID" 1
    check_value "飞书 App Secret" "$LARK_APP_SECRET" 1
    if [ -n "$LARK_SELF_URL" ]; then
      v_ok "飞书公网回调地址已填写"
    else
      v_warn "飞书没有公网 HTTPS 地址，事件回调不可用"
    fi
  fi
  if [ "$PLATFORM_SATORI" -eq 1 ]; then
    check_value "Satori endpoint" "$SATORI_ENDPOINT" 1
  fi
  if [ -n "${SEL_PLUGIN[github]:-}" ]; then
    check_value "GitHub Token" "$GITHUB_TOKEN" 0
  fi

  msg ""
  if [ "$VERIFY_FAIL" -eq 0 ] && [ "$VERIFY_WARN" -eq 0 ]; then
    ok "自动校验全部通过：已选配的插件、容器和配置都正常。"
  elif [ "$VERIFY_FAIL" -eq 0 ]; then
    warn "自动校验通过，但有 ${VERIFY_WARN} 条警告；按上面的提示补齐即可。"
  else
    warn "自动校验发现 ${VERIFY_FAIL} 项失败、${VERIFY_WARN} 条警告。"
    warn "先按失败项修复，再看日志：cd \"$INSTALL_DIR\" && ${COMPOSE[*]} logs --tail=100"
  fi
}

# 失败项逐项重新配置：一次只改一项，改完重跑校验；多项就循环。
repair_one() {
  local item="$1" p changed=1
  case "$item" in
    "PostgreSQL 主机") PG_HOST=$(ask "PostgreSQL 主机" "$PG_HOST") ;;
    "PostgreSQL 端口") PG_PORT=$(ask "PostgreSQL 端口" "$PG_PORT") ;;
    "PostgreSQL 库名") PG_DB=$(ask "PostgreSQL 数据库名" "$PG_DB") ;;
    "PostgreSQL 用户") PG_USER=$(ask "PostgreSQL 用户名" "$PG_USER") ;;
    "PostgreSQL 密码") PG_PASSWORD=$(ask_secret "PostgreSQL 密码" "$(gen_secret)") ;;
    "MySQL 主机") MYSQL_HOST=$(ask "MySQL 主机" "$MYSQL_HOST") ;;
    "MySQL 端口") MYSQL_PORT=$(ask "MySQL 端口" "$MYSQL_PORT") ;;
    "MySQL 库名") MYSQL_DB=$(ask "MySQL 数据库名" "$MYSQL_DB") ;;
    "MySQL 用户") MYSQL_USER=$(ask "MySQL 用户名" "$MYSQL_USER") ;;
    "MySQL 密码") MYSQL_PASSWORD=$(ask_secret "MySQL 密码" "$MYSQL_PASSWORD") ;;
    "Redis 密码") REDIS_PASSWORD=$(ask_secret "Redis 密码" "$(gen_secret)") ;;
    "NapCat WebUI Token") NAPCAT_WEBUI_TOKEN=$(ask_secret "NapCat WebUI Token" "$(gen_secret)") ;;
    "Caddy 域名")
      DOMAIN=$(strip_scheme "$(ask "Caddy 域名" "$DOMAIN")")
      CADDY=1 ;;
    "Caddy ACME 邮箱") ACME_EMAIL=$(ask "Caddy ACME 邮箱" "$ACME_EMAIL") ;;
    "OneBot selfId") ONEBOT_SELF_ID=$(ask "机器人 QQ 号（selfId）" "$ONEBOT_SELF_ID") ;;
    "OneBot endpoint") ONEBOT_ENDPOINT=$(ask "OneBot WebSocket 地址" "$ONEBOT_ENDPOINT") ;;
    "QQ 官方 AppID") QQ_ID=$(ask "QQ 官方 AppID" "$QQ_ID") ;;
    "QQ 官方 AppSecret") QQ_KEY=$(ask_secret "QQ 官方 AppSecret" "$QQ_KEY") ;;
    "QQ 官方 Token") QQ_TOKEN=$(ask_secret "QQ 官方 Token" "$QQ_TOKEN") ;;
    "Telegram Token") TELEGRAM_TOKEN=$(ask_secret "Telegram Bot Token" "$TELEGRAM_TOKEN") ;;
    "Discord Token") DISCORD_TOKEN=$(ask_secret "Discord Bot Token" "$DISCORD_TOKEN") ;;
    "KOOK Token") KOOK_TOKEN=$(ask_secret "KOOK Bot Token" "$KOOK_TOKEN") ;;
    "飞书 App ID") LARK_APP_ID=$(ask "飞书 App ID" "$LARK_APP_ID") ;;
    "飞书 App Secret") LARK_APP_SECRET=$(ask_secret "飞书 App Secret" "$LARK_APP_SECRET") ;;
    "飞书没有公网 HTTPS 地址，事件回调不可用")
      LARK_SELF_URL=$(ask "飞书公网 HTTPS 地址（如 https://bot.example.com）" "$LARK_SELF_URL") ;;
    "Satori endpoint") SATORI_ENDPOINT=$(ask "Satori WebSocket 地址" "$SATORI_ENDPOINT") ;;
    "Koishi 端口")
      p=$(ask "Koishi 控制台端口" "$KOISHI_PORT")
      if [[ "$p" =~ ^[0-9]+$ ]] && [ "$p" -ge 1 ] && [ "$p" -le 65535 ]; then
        KOISHI_PORT="$p"
      else
        warn "端口必须是 1-65535 的数字，保留原值 $KOISHI_PORT。"
        changed=0
      fi ;;
    *"容器"*|*"健康检查"*)
      # 容器类不重新问参数，下面统一 up -d + restart
      ;;
    "docker-compose.yml 解析失败"|"文件 "*|"插件配置 "*|"依赖 "*)
      changed=0
      warn "「$item」属于生成结果问题，不单独改参数；请重新运行脚本或看日志。" ;;
    *)
      changed=0
      warn "「$item」没有对应的交互配置，跳过。" ;;
  esac
  [ "$changed" -eq 1 ] && return 0
  return 1
}

repair_failed_items() {
  local attempt=0 item changed
  while [ "$VERIFY_FAIL" -gt 0 ] && [ "$attempt" -lt 3 ]; do
    attempt=$((attempt + 1))
    title "第 ${attempt} 轮：逐项修复未通过的配置"
    msg "失败项会一项一项重新询问；改完自动重写配置、重启容器并重新校验。"
    changed=0
    for item in "${VERIFY_FAIL_KEYS[@]}"; do
      msg ""
      msg "${C_BOLD}处理：${item}${C_RESET}"
      if repair_one "$item"; then
        changed=1
      fi
    done
    if [ "$changed" -eq 0 ]; then
      warn "没有可交互修复的项；停止自动修复，请按日志处理。"
      break
    fi
    write_koishi_yml
    write_dotenv
    write_caddyfile
    "${COMPOSE[@]}" up -d >/dev/null 2>&1 || warn "重新应用配置失败，请手动执行：cd \"$INSTALL_DIR\" && ${COMPOSE[*]} up -d"
    "${COMPOSE[@]}" restart >/dev/null 2>&1 || true
    verify_runtime
  done
}

do_install() {
  cd "$INSTALL_DIR"

  if [ "$DRY_RUN" -eq 1 ]; then
    title "干跑校验"
    if "${COMPOSE[@]}" version >/dev/null 2>&1; then
      "${COMPOSE[@]}" config >/dev/null && ok "docker-compose.yml 语法检查通过"
    else
      warn "本机没有 Docker Compose，跳过 compose config 校验"
    fi
    if command -v python3 >/dev/null 2>&1; then
      python3 - <<'PY' || warn "koishi.yml 不是合法 YAML（请检查缩进）"
import sys
try:
    import yaml
except ImportError:
    print("PyYAML 未安装，跳过 YAML 解析")
    sys.exit(0)
with open('koishi.yml', encoding='utf-8') as f:
    data = yaml.safe_load(f)
print("koishi.yml YAML 解析通过，plugins=%d" % len(data.get('plugins', {})))
PY
    fi
    msg ""
    msg "生成的文件："
    find "$INSTALL_DIR" -maxdepth 1 -type f -printf '  %f\n' | sort
    msg ""
    msg "真正装机时执行："
    msg "  cd \"$INSTALL_DIR\" && ${COMPOSE[*]} up -d --build"
    return 0
  fi

  if [ "$AUTO_START" -eq 0 ]; then
    verify_static
    ok "已生成配置；按 --no-auto-start 跳过构建和启动。"
    msg "手动装机：cd \"$INSTALL_DIR\" && ${COMPOSE[*]} up -d --build"
    return 0
  fi

  [ "$NON_INTERACTIVE" -eq 0 ] && sleep 3

  title "构建镜像"
  "${COMPOSE[@]}" build --pull || die "镜像构建失败，请看上面的 npm 报错。"
  ok "镜像构建完成"

  title "启动容器"
  "${COMPOSE[@]}" up -d || die "容器启动失败，请执行：cd \"$INSTALL_DIR\" && ${COMPOSE[*]} logs --tail=100"
  ok "容器已启动"

  title "等待 Koishi 就绪"
  if wait_http "http://127.0.0.1:${KOISHI_PORT}/"; then
    ok "Koishi 控制台已响应"
  else
    warn "控制台 90 秒内未响应，可能还在启动。请查看日志：${COMPOSE[*]} logs -f koishi"
  fi

  msg ""
  msg "${C_BOLD}访问地址${C_RESET}"
  local ip
  ip=$(hostname -I 2>/dev/null | awk '{print $1}')
  msg "  http://${ip:-127.0.0.1}:${KOISHI_PORT}/"
  if [ "$CADDY" -eq 1 ] && [ "$DOMAIN" != ":80" ]; then
    msg "  https://${DOMAIN}/"
  fi

  if [ "$NAPCAT" -eq 1 ]; then
    msg ""
    msg "${C_BOLD}NapCat 首次登录${C_RESET}"
    msg "  1. 在你自己的电脑上建 SSH 隧道："
    msg "       ssh -L 6099:127.0.0.1:6099 用户名@服务器IP"
    msg "  2. 浏览器打开："
    msg "       http://127.0.0.1:6099/webui?token=${NAPCAT_WEBUI_TOKEN}"
    msg "  3. 扫码登录 QQ，然后在「网络配置」启用 WebSocket 服务端（3001）。"
    msg "  4. 回 Koishi 控制台确认 adapter-onebot 在线；给机器人发消息测试。"
    msg "  5. 看扫码日志：cd \"$INSTALL_DIR\" && ${COMPOSE[*]} logs --tail=80 napcat"
  fi

  if [ "$PLATFORM_LARK" -eq 1 ]; then
    msg ""
    msg "${C_BOLD}飞书回调${C_RESET}"
    if [ -n "$LARK_SELF_URL" ]; then
      msg "  事件订阅请求地址：${LARK_SELF_URL}/feishu"
    else
      msg "  你没有填公网 HTTPS 地址，飞书无法回调。请补公网地址后在控制台改 adapter-lark。"
    fi
  fi

  verify_runtime
  if [ "$VERIFY_FAIL" -gt 0 ] && [ "$NON_INTERACTIVE" -eq 0 ]; then
    repair_failed_items
  fi

  msg ""
  msg "${C_BOLD}常用命令${C_RESET}"
  msg "  cd \"$INSTALL_DIR\""
  msg "  ${COMPOSE[*]} ps"
  msg "  ${COMPOSE[*]} logs -f koishi"
  msg "  ${COMPOSE[*]} restart koishi"
  msg ""
  ok "安装完成。先去控制台「插件配置」检查标红的必填项。"
}

# -----------------------------------------------------------------------------
# 帮助 / 参数
# -----------------------------------------------------------------------------
usage() {
  cat <<EOF
${APP_NAME} v${APP_VERSION}

从零安装 Koishi，交互式选平台、选插件、配参数、起可选容器，最后自动装机。

用法：
  sudo -i                 # 先进入 root shell
  bash install.sh [选项]

选项：
  --dir PATH         安装目录默认值（运行后仍会提示输入，回车使用它）
  --port NUM         控制台端口（默认 $DEFAULT_PORT）
  --domain DOMAIN    Caddy 使用的域名（会自动启用 Caddy）
  --email EMAIL      Let's Encrypt 通知邮箱
  --dry-run          只生成并校验配置，不构建/启动
  --demo             使用演示选项（配合 --dry-run 看生成结果）
  --non-interactive  全部用默认值，不提问（适合 CI）
  --skip-docker      跳过 Docker 检查（隐含 --dry-run）
  --no-auto-start    只生成配置，不构建/启动容器
  -h, --help         显示帮助
  -V, --version      显示版本

示例：
  # 正常安装（推荐，先 sudo -i）
  bash install.sh

  # 先看会生成什么，不实际装机
  bash install.sh --dry-run --demo

  # 指定目录和端口
  bash install.sh --dir /opt/koishi --port 5140

安全提示：
  - .env 和 koishi.yml 含密码/Token，权限 600，已加入 .gitignore。
  - NapCat WebUI 默认只绑定 127.0.0.1，远程请用 SSH 隧道。
  - 协议端有账号风控风险，建议使用不重要的 QQ 小号。

仓库：$REPO_URL
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dir) INSTALL_DIR="${2:-}"; shift 2 ;;
      --port) KOISHI_PORT="${2:-}"; shift 2 ;;
      --domain) DOMAIN="$(strip_scheme "${2:-}")"; CADDY=1; shift 2 ;;
      --email) ACME_EMAIL="${2:-}"; shift 2 ;;
      --dry-run) DRY_RUN=1; shift ;;
      --demo) DEMO=1; shift ;;
      --non-interactive) NON_INTERACTIVE=1; shift ;;
      --skip-docker) SKIP_DOCKER=1; DRY_RUN=1; shift ;;
      --no-auto-start) AUTO_START=0; shift ;;
      -h|--help) usage; exit 0 ;;
      -V|--version) printf '%s %s\n' "$APP_NAME" "$APP_VERSION"; exit 0 ;;
      *) die "未知参数：$1（用 --help 查看用法）" ;;
    esac
  done
}

apply_demo() {
  [ "$DEMO" -eq 1 ] || return 0
  NON_INTERACTIVE=1
  DRY_RUN=1
  INSTALL_DIR="${INSTALL_DIR:-$DEFAULT_DIR}"
  KOISHI_PORT="15140"
  DB_KIND="postgres"; PG_CONTAINER=1; PG_PASSWORD="demo-postgres-pass"
  REDIS_CONTAINER=1; REDIS_PASSWORD="demo-redis-pass"
  NAPCAT=1; NAPCAT_QQ="1000000000"; NAPCAT_WEBUI_TOKEN="demo-napcat-token"
  CADDY=0; DOMAIN=""
  PLATFORM_QQ=0
  PLATFORM_TELEGRAM=1; TELEGRAM_TOKEN="123456:demo"
  PLATFORM_DISCORD=1; DISCORD_TOKEN="demo-discord-token"
  PLATFORM_LARK=1; LARK_APP_ID="cli_demo"; LARK_APP_SECRET="demo-secret"; LARK_SELF_URL="https://bot.example.com"
  PLATFORM_ONEBOT=1; ONEBOT_SELF_ID="1000000000"; ONEBOT_ENDPOINT="ws://napcat:3001"; ONEBOT_TOKEN=""
  PLATFORM_SATORI=0
}

preflight() {
  [ -r /dev/tty ] || [ "$NON_INTERACTIVE" -eq 1 ] || die "当前没有可交互终端。请直接运行脚本，不要用 curl | bash。"
  case "$(uname -s)" in
    Linux) ;;
    *) die "目前只支持 Linux / WSL2。macOS 请用 Docker Desktop 手动部署。" ;;
  esac
  case "$(uname -m)" in
    x86_64|amd64|aarch64|arm64) ;;
    *) die "不支持的 CPU 架构：$(uname -m)" ;;
  esac
  command -v curl >/dev/null 2>&1 || die "缺少 curl，请先安装：apt install curl / dnf install curl"
  command -v tar >/dev/null 2>&1 || true
  if [ "$(id -u)" -ne 0 ] && ! command -v sudo >/dev/null 2>&1; then
    warn "非 root 且没有 sudo；如果 Docker 已可用仍可继续，否则会失败。"
  fi
}

banner() {
  cat <<EOF
${C_CYAN}${C_BOLD}
  ██╗  ██╗ ██████╗ ██╗███████╗██╗  ██╗██╗
  ██║ ██╔╝██╔═══██╗██║██╔════╝██║  ██║██║
  █████╔╝ ██║   ██║██║███████╗███████║██║
  ██╔═██╗ ██║   ██║██║╚════██║██╔══██║██║
  ██║  ██╗╚██████╔╝██║███████║██║  ██║██║
  ╚═╝  ╚═╝ ╚═════╝ ╚═╝╚══════╝╚═╝  ╚═╝╚═╝
${C_RESET}
  Koishi 从零一键安装 · ${APP_NAME} v${APP_VERSION}
  交互选平台 / 选插件 / 配参数 / 起容器 / 自动装机
  仓库：${REPO_URL}
EOF
}

main() {
  parse_args "$@"
  banner
  apply_demo
  preflight
  load_catalog

  if [ "$DEMO" -eq 0 ]; then
    select_general
    select_database
    select_containers
    select_plugin_bundles
    select_platforms
  else
    # demo 下把基础层和演示插件装齐
    add_plugin "database-postgres"
    for k in console market help admin http commands config logger insight status sandbox assets-local server \
             group-welcome group-verification anti-repeat keyword-reply group-manage mute batchkick group-notice \
             chatluna chatluna-openai-adapter chatluna-character chatluna-long-memory \
             bilibili-notify rss github music-link weather \
             puppeteer canvas cron markdown \
             adapter-onebot adapter-telegram adapter-discord adapter-lark; do
      add_plugin "$k"
    done
    GITHUB_TOKEN="demo-github-token"
  fi

  ensure_docker
  write_project
  show_summary
  do_install
  if [ "${VERIFY_FAIL:-0}" -gt 0 ]; then
    exit 1
  fi
}

main "$@"
