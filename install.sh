#!/bin/sh
# ==========================================
# MicroWARP one-click installer (Linux)
# ==========================================
# Installs Docker + Compose when missing, writes <dir>/docker-compose.yml and
# <dir>/.env (watchdog enabled, restart: always), starts the container and
# waits until the egress IP has been obtained and logged.
#
# Usage: sh install.sh [options]   (see --help)
# shellcheck shell=sh
set -u

DEFAULT_IMAGE="ghcr.io/ccbkkb/microwarp:latest"
LOCAL_IMAGE="microwarp:local"
DEFAULT_DIR="/opt/microwarp"

log()  { printf '%s\n' "[MicroWARP] $*"; }
warn() { printf '%s\n' "[MicroWARP] ⚠️  $*" >&2; }
die()  { printf '%s\n' "[MicroWARP] ❌ $*" >&2; exit 1; }

usage() {
    cat <<'EOF'
MicroWARP 一键安装脚本

用法:
  sh install.sh [选项]

选项:
  --dir DIR               安装目录（默认 /opt/microwarp）
  --host ADDR             宿主机监听地址（默认 127.0.0.1；设为 0.0.0.0 可对外开放）
  --port PORT             宿主机监听端口（默认 1080）
  --user USER             SOCKS5 用户名（默认 microwarp）
  --pass PASS             SOCKS5 密码（默认随机生成）
  --no-auth               允许无认证 SOCKS5（ALLOW_NO_AUTH=1，仅建议配合回环监听）
  --protocol PROTO        隧道协议: wireguard（默认）| masque
  --image IMAGE           使用/拉取指定镜像（不本地构建）
  --pull                  强制拉取 ghcr.io/ccbkkb/microwarp:latest
  --build                 强制从脚本所在目录的源码构建本地镜像
  --uninstall             停止并移除容器与安装目录（保留 WARP 身份数据卷）
  --purge                 与 --uninstall 连用：同时删除 WARP 身份数据卷
  -h, --help              显示本帮助

环境变量（等价于对应选项）:
  MICROWARP_DIR MICROWARP_HOST MICROWARP_PORT MICROWARP_USER MICROWARP_PASS
  MICROWARP_NO_AUTH MICROWARP_PROTOCOL MICROWARP_IMAGE
  MICROWARP_DOCKER_INSTALL_URL  自定义 Docker 安装脚本地址（默认 https://get.docker.com）
  MICROWARP_COMPOSE_URL         自定义 Docker Compose 下载地址（GitHub 直连失败时使用）

说明:
  * 脚本位于项目目录内（存在 Dockerfile 与 entrypoint.sh）且未指定 --image/--pull 时，
    默认从本地源码构建镜像（包含看门狗 / 出口 IP 监测）；否则拉取公开镜像。
  * 重复运行会复用已有 .env 中的认证信息、端口与协议；显式参数可覆盖。
  * 自动重启依赖 Docker 重启策略，生成的 compose 已设置 restart: always。
EOF
}

# ---- help works without root ----
for _arg in "$@"; do
    case "$_arg" in
        -h|--help) usage; exit 0 ;;
    esac
done

# ---- root required ----
if [ "$(id -u)" -ne 0 ]; then
    if [ -f "$0" ] && command -v sudo >/dev/null 2>&1; then
        case "$0" in
            /*) _self="$0" ;;
            *)  _self="$(pwd)/$0" ;;
        esac
        exec sudo -- sh "$_self" "$@"
    fi
    die "请以 root 身份运行（例如：sudo sh install.sh，或 curl ... | sudo sh）"
fi

# ==========================================
# Argument parsing
# ==========================================
ARG_DIR=""
ARG_HOST=""
ARG_PORT=""
ARG_USER=""
ARG_PASS=""
ARG_NOAUTH=0
ARG_PROTOCOL=""
ARG_IMAGE=""
ARG_MODE=""
ARG_UNINSTALL=0
ARG_PURGE=0

need_value() {
    [ "$#" -ge 2 ] || die "选项 $1 缺少参数值"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dir)      need_value "$@"; ARG_DIR="$2"; shift 2 ;;
        --dir=*)    ARG_DIR="${1#*=}"; shift ;;
        --host)     need_value "$@"; ARG_HOST="$2"; shift 2 ;;
        --host=*)   ARG_HOST="${1#*=}"; shift ;;
        --port)     need_value "$@"; ARG_PORT="$2"; shift 2 ;;
        --port=*)   ARG_PORT="${1#*=}"; shift ;;
        --user)     need_value "$@"; ARG_USER="$2"; shift 2 ;;
        --user=*)   ARG_USER="${1#*=}"; shift ;;
        --pass)     need_value "$@"; ARG_PASS="$2"; shift 2 ;;
        --pass=*)   ARG_PASS="${1#*=}"; shift ;;
        --no-auth)  ARG_NOAUTH=1; shift ;;
        --protocol) need_value "$@"; ARG_PROTOCOL="$2"; shift 2 ;;
        --protocol=*) ARG_PROTOCOL="${1#*=}"; shift ;;
        --image)    need_value "$@"; ARG_IMAGE="$2"; shift 2 ;;
        --image=*)  ARG_IMAGE="${1#*=}"; shift ;;
        --build)    ARG_MODE="build"; shift ;;
        --pull)     ARG_MODE="pull"; shift ;;
        --uninstall) ARG_UNINSTALL=1; shift ;;
        --purge)    ARG_PURGE=1; shift ;;
        *)          die "未知参数: $1（使用 --help 查看用法）" ;;
    esac
done

# ==========================================
# Effective configuration (flags > env > previous .env > defaults)
# ==========================================
INSTALL_DIR="${ARG_DIR:-${MICROWARP_DIR:-$DEFAULT_DIR}}"
ENV_FILE="$INSTALL_DIR/.env"
COMPOSE_FILE="$INSTALL_DIR/docker-compose.yml"

PREV_SOCKS_USER=""
PREV_SOCKS_PASS=""
PREV_ALLOW_NO_AUTH=""
PREV_BIND_HOST=""
PREV_BIND_PORT=""
PREV_TUNNEL_PROTOCOL=""
if [ -f "$ENV_FILE" ]; then
    PREV_SOCKS_USER="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${SOCKS_USER:-}" )"
    PREV_SOCKS_PASS="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${SOCKS_PASS:-}" )"
    PREV_ALLOW_NO_AUTH="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${ALLOW_NO_AUTH:-}" )"
    PREV_BIND_HOST="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${BIND_HOST:-}" )"
    PREV_BIND_PORT="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${BIND_PORT:-}" )"
    PREV_TUNNEL_PROTOCOL="$( . "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${TUNNEL_PROTOCOL:-}" )"
fi

BIND_HOST="${ARG_HOST:-${MICROWARP_HOST:-${PREV_BIND_HOST:-127.0.0.1}}}"
BIND_PORT="${ARG_PORT:-${MICROWARP_PORT:-${PREV_BIND_PORT:-1080}}}"
RAW_PROTOCOL="${ARG_PROTOCOL:-${MICROWARP_PROTOCOL:-${PREV_TUNNEL_PROTOCOL:-wireguard}}}"

# ==========================================
# Helpers
# ==========================================
gen_password() {
    if [ -r /dev/urandom ] && command -v tr >/dev/null 2>&1 && command -v head >/dev/null 2>&1; then
        _pw="$(LC_ALL=C tr -dc 'a-f0-9' < /dev/urandom 2>/dev/null | head -c 20 2>/dev/null || true)"
        if [ "${#_pw}" -eq 20 ]; then
            printf '%s' "$_pw"
            return 0
        fi
    fi
    _seed="$(date +%s 2>/dev/null || echo 0)-$$-$(uname -n 2>/dev/null || true)"
    _fallback="$(printf '%s' "$_seed" | cksum | awk '{print $1 $2}')"
    printf '%s' "${_fallback}00000000000000000000" | cut -c1-20
}

detect_src_dir() {
    SCRIPT_DIR=""
    HAVE_LOCAL_SRC=0
    case "$0" in
        */*)
            if [ -d "$(dirname "$0")" ]; then
                SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
            fi
            ;;
        *)
            if [ -f "$0" ]; then
                SCRIPT_DIR="$(pwd -P)"
            fi
            ;;
    esac
    if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/Dockerfile" ] && [ -f "$SCRIPT_DIR/entrypoint.sh" ]; then
        HAVE_LOCAL_SRC=1
    fi
}

detect_compose() {
    COMPOSE=""
    if docker compose version >/dev/null 2>&1; then
        COMPOSE="docker compose"
        return 0
    fi
    if command -v docker-compose >/dev/null 2>&1; then
        _v="$(docker-compose version --short 2>/dev/null | head -n 1 || true)"
        case "$_v" in
            2.*) COMPOSE="docker-compose"; return 0 ;;
        esac
    fi
    return 1
}

# ==========================================
# Docker / Compose installation
# ==========================================
start_docker() {
    if docker info >/dev/null 2>&1; then
        return 0
    fi
    log "启动 Docker 服务..."
    if command -v systemctl >/dev/null 2>&1; then
        systemctl enable --now docker >/dev/null 2>&1 || systemctl start docker >/dev/null 2>&1 || true
    fi
    if ! docker info >/dev/null 2>&1 && command -v service >/dev/null 2>&1; then
        service docker start >/dev/null 2>&1 || true
    fi
    if ! docker info >/dev/null 2>&1 && command -v rc-service >/dev/null 2>&1; then
        rc-update add docker default >/dev/null 2>&1 || true
        rc-service docker start >/dev/null 2>&1 || true
    fi
    if ! docker info >/dev/null 2>&1 && command -v dockerd >/dev/null 2>&1; then
        nohup dockerd >/var/log/microwarp-dockerd.log 2>&1 &
        sleep 2
    fi
    _i=0
    while [ "$_i" -lt 30 ]; do
        if docker info >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
        _i=$((_i + 1))
    done
    return 1
}

install_docker() {
    log "未检测到 Docker，正在安装 Docker Engine..."
    _url="${MICROWARP_DOCKER_INSTALL_URL:-https://get.docker.com}"
    _tmp="$(mktemp /tmp/microwarp-get-docker.XXXXXX 2>/dev/null || echo /tmp/microwarp-get-docker.$$.sh)"
    _downloaded=0
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 20 "$_url" -o "$_tmp" && _downloaded=1 || warn "下载 Docker 安装脚本失败: $_url"
    elif command -v wget >/dev/null 2>&1; then
        wget -T 20 -qO "$_tmp" "$_url" && _downloaded=1 || warn "下载 Docker 安装脚本失败: $_url"
    else
        warn "未找到 curl/wget，跳过官方安装脚本"
    fi
    if [ "$_downloaded" -eq 1 ] && [ -s "$_tmp" ]; then
        log "执行 Docker 官方安装脚本..."
        sh "$_tmp" || warn "Docker 官方安装脚本执行失败，尝试系统软件包回退"
    fi
    rm -f "$_tmp"

    if ! command -v docker >/dev/null 2>&1; then
        log "尝试通过系统软件包管理器安装 Docker..."
        if command -v apt-get >/dev/null 2>&1; then
            export DEBIAN_FRONTEND=noninteractive
            apt-get update -y || true
            apt-get install -y docker.io || true
            apt-get install -y docker-compose-v2 >/dev/null 2>&1 || apt-get install -y docker-compose-plugin >/dev/null 2>&1 || apt-get install -y docker-compose >/dev/null 2>&1 || true
        elif command -v dnf >/dev/null 2>&1; then
            dnf install -y docker || dnf install -y moby-engine || true
            dnf install -y docker-compose-plugin >/dev/null 2>&1 || true
        elif command -v yum >/dev/null 2>&1; then
            yum install -y docker || yum install -y docker-ce || true
            yum install -y docker-compose-plugin >/dev/null 2>&1 || true
        elif command -v apk >/dev/null 2>&1; then
            apk add --no-cache docker docker-cli-compose || apk add --no-cache docker || true
        elif command -v pacman >/dev/null 2>&1; then
            pacman -Sy --noconfirm docker docker-compose || true
        fi
    fi

    command -v docker >/dev/null 2>&1 || die "Docker 安装失败，请手动安装 Docker 后重试：https://docs.docker.com/engine/install/"
    start_docker || die "Docker 已安装但守护进程未就绪，请检查 systemctl status docker / service docker status"
}

ensure_compose() {
    if detect_compose; then
        return 0
    fi
    log "未检测到 Docker Compose v2，尝试安装..."
    if command -v apt-get >/dev/null 2>&1; then
        apt-get install -y docker-compose-v2 >/dev/null 2>&1 || apt-get install -y docker-compose-plugin >/dev/null 2>&1 || true
    elif command -v apk >/dev/null 2>&1; then
        apk add --no-cache docker-cli-compose >/dev/null 2>&1 || true
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y docker-compose-plugin >/dev/null 2>&1 || true
    elif command -v yum >/dev/null 2>&1; then
        yum install -y docker-compose-plugin >/dev/null 2>&1 || true
    fi
    if detect_compose; then
        return 0
    fi
    _arch="$(uname -m 2>/dev/null || echo unknown)"
    case "$_arch" in
        x86_64|amd64)  _carch="x86_64" ;;
        aarch64|arm64) _carch="aarch64" ;;
        armv7l|armhf|armv7) _carch="armv7" ;;
        *) _carch="" ;;
    esac
    if [ -n "$_carch" ]; then
        _url="${MICROWARP_COMPOSE_URL:-https://github.com/docker/compose/releases/latest/download/docker-compose-linux-${_carch}}"
        _dir="/usr/local/lib/docker/cli-plugins"
        mkdir -p "$_dir"
        log "下载 Docker Compose v2: $_url"
        if command -v curl >/dev/null 2>&1; then
            curl -fsSL --connect-timeout 20 "$_url" -o "$_dir/docker-compose" || warn "下载 Docker Compose 失败"
        elif command -v wget >/dev/null 2>&1; then
            wget -T 20 -qO "$_dir/docker-compose" "$_url" || warn "下载 Docker Compose 失败"
        fi
        chmod +x "$_dir/docker-compose" 2>/dev/null || true
    fi
    detect_compose || die "无法安装 Docker Compose v2，请手动安装后重试：https://docs.docker.com/compose/install/"
}

# ==========================================
# Uninstall
# ==========================================
do_uninstall() {
    case "$INSTALL_DIR" in
        *..*) die "拒绝操作包含 .. 的路径: $INSTALL_DIR" ;;
        ''|'/'|'/usr'|'/etc'|'/var'|'/opt'|'/home'|'/root'|'/bin'|'/sbin'|'/tmp')
            die "拒绝操作危险路径: $INSTALL_DIR" ;;
    esac
    if [ ! -f "$COMPOSE_FILE" ] || ! grep -q 'Generated by MicroWARP' "$COMPOSE_FILE" 2>/dev/null; then
        warn "未在 $INSTALL_DIR 找到本安装器生成的 docker-compose.yml，跳过清理"
        return 0
    fi
    if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        if detect_compose; then
            log "停止并移除 MicroWARP 容器..."
            if [ "$ARG_PURGE" -eq 1 ]; then
                ( cd "$INSTALL_DIR" && $COMPOSE down -v ) || warn "docker compose down -v 失败"
            else
                ( cd "$INSTALL_DIR" && $COMPOSE down ) || warn "docker compose down 失败"
            fi
        fi
        if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx 'microwarp'; then
            docker rm -f microwarp >/dev/null 2>&1 || true
        fi
        if [ "$ARG_PURGE" -eq 1 ]; then
            docker volume rm microwarp_warp-data >/dev/null 2>&1 || true
        fi
    else
        warn "Docker 不可用或未运行，仅清理安装目录"
    fi
    rm -rf "$INSTALL_DIR"
    log "已删除安装目录: $INSTALL_DIR"
    if [ "$ARG_PURGE" -eq 1 ]; then
        log "已移除 WARP 身份数据卷 microwarp_warp-data"
    else
        log "已保留 WARP 身份数据卷 microwarp_warp-data（下次安装可复用）"
    fi
}

if [ "$ARG_UNINSTALL" -eq 1 ]; then
    do_uninstall
    exit 0
fi

# ==========================================
# Validate configuration
# ==========================================
case "$RAW_PROTOCOL" in
    wireguard|wg|wg0|kernel) TUNNEL_PROTOCOL="wireguard" ;;
    masque|usque|h3|http3|quic) TUNNEL_PROTOCOL="masque" ;;
    *) die "不支持的协议: $RAW_PROTOCOL（支持 wireguard | masque）" ;;
esac

case "$BIND_PORT" in
    ''|*[!0-9]*) die "端口无效: $BIND_PORT" ;;
esac
[ "$BIND_PORT" -ge 1 ] && [ "$BIND_PORT" -le 65535 ] || die "端口超出范围: $BIND_PORT"

_raw_host="$BIND_HOST"
case "$_raw_host" in
    \[*\]) _raw_host="${_raw_host#\[}"; _raw_host="${_raw_host%\]}" ;;
esac
case "$_raw_host" in
    ''|*[!A-Za-z0-9.:_-]*) die "监听地址无效: $BIND_HOST" ;;
esac
case "$_raw_host" in
    *:*) BIND_HOST="[$_raw_host]" ;;
    *)   BIND_HOST="$_raw_host" ;;
esac

NOAUTH_ENV="${MICROWARP_NO_AUTH:-}"
case "$NOAUTH_ENV" in
    1|true|yes|on) NOAUTH_ENV=1 ;;
    *) NOAUTH_ENV=0 ;;
esac
AUTH_OVERRIDE=0
[ -n "$ARG_USER" ] && AUTH_OVERRIDE=1
[ -n "$ARG_PASS" ] && AUTH_OVERRIDE=1
[ -n "${MICROWARP_USER:-}" ] && AUTH_OVERRIDE=1
[ -n "${MICROWARP_PASS:-}" ] && AUTH_OVERRIDE=1

if [ "$ARG_NOAUTH" -eq 1 ] || [ "$NOAUTH_ENV" = "1" ]; then
    ALLOW_NO_AUTH=1
    SOCKS_USER=""
    SOCKS_PASS=""
elif [ "$AUTH_OVERRIDE" -eq 0 ] && [ "$PREV_ALLOW_NO_AUTH" = "1" ]; then
    ALLOW_NO_AUTH=1
    SOCKS_USER=""
    SOCKS_PASS=""
else
    ALLOW_NO_AUTH=0
    SOCKS_USER="${ARG_USER:-${MICROWARP_USER:-${PREV_SOCKS_USER:-microwarp}}}"
    SOCKS_PASS="${ARG_PASS:-${MICROWARP_PASS:-${PREV_SOCKS_PASS:-}}}"
    [ -n "$SOCKS_USER" ] || die "SOCKS 用户名不能为空"
    [ -n "$SOCKS_PASS" ] || SOCKS_PASS="$(gen_password)"
fi

validate_cred() {
    _cname="$1"
    _cval="$2"
    [ -n "$_cval" ] || die "${_cname} 不能为空"
    printf '%s' "$_cval" | grep -Eq '^[A-Za-z0-9._~@%+=:,/!?^&*()#$+-]+$' || \
        die "${_cname} 含不支持的字符（允许：字母、数字及 . _ ~ @ % + = : , / ! ? ^ & * ( ) # \$ -）"
}
if [ "$ALLOW_NO_AUTH" != "1" ]; then
    validate_cred "SOCKS 用户名" "$SOCKS_USER"
    validate_cred "SOCKS 密码" "$SOCKS_PASS"
fi

# ==========================================
# Resolve image / build mode
# ==========================================
detect_src_dir
if [ -n "$ARG_IMAGE" ] && [ "$ARG_MODE" = "build" ]; then
    die "--image 与 --build 不能同时使用"
fi
if [ "$ARG_MODE" = "build" ] || { [ -z "$ARG_MODE" ] && [ -z "$ARG_IMAGE" ] && [ -z "${MICROWARP_IMAGE:-}" ] && [ "$HAVE_LOCAL_SRC" -eq 1 ]; }; then
    [ "$HAVE_LOCAL_SRC" -eq 1 ] || die "本地源码模式需要 Dockerfile 与 entrypoint.sh（请在项目目录内运行，或改用 --image）"
    MODE="build"
    IMAGE="$LOCAL_IMAGE"
elif [ -n "$ARG_IMAGE" ]; then
    MODE="pull"
    IMAGE="$ARG_IMAGE"
elif [ -n "${MICROWARP_IMAGE:-}" ]; then
    MODE="pull"
    IMAGE="$MICROWARP_IMAGE"
else
    MODE="pull"
    IMAGE="$DEFAULT_IMAGE"
fi
case "$IMAGE" in
    ''|*[!A-Za-z0-9._/:@-]*) die "镜像名无效: $IMAGE" ;;
esac

# ==========================================
# Install Docker / Compose when missing
# ==========================================
if command -v docker >/dev/null 2>&1; then
    start_docker || die "Docker 守护进程未运行且无法启动，请先启动 Docker 后重试"
else
    install_docker
fi
detect_compose || ensure_compose

# ==========================================
# Write install directory
# ==========================================
write_files() {
    mkdir -p "$INSTALL_DIR" || die "无法创建安装目录: $INSTALL_DIR"
    if [ "$MODE" = "build" ]; then
        _src_real="$(cd "$SCRIPT_DIR" && pwd -P)"
        _dst_real="$(cd "$INSTALL_DIR" && pwd -P)"
        if [ "$_src_real" != "$_dst_real" ]; then
            cp "$SCRIPT_DIR/Dockerfile" "$INSTALL_DIR/Dockerfile" || die "复制 Dockerfile 失败"
            cp "$SCRIPT_DIR/entrypoint.sh" "$INSTALL_DIR/entrypoint.sh" || die "复制 entrypoint.sh 失败"
        fi
        chmod +x "$INSTALL_DIR/entrypoint.sh" 2>/dev/null || true
    fi

    _old_umask="$(umask)"
    umask 077
    {
        printf '%s\n' '# MicroWARP installer configuration (generated by install.sh)'
        printf "BIND_HOST='%s'\n" "$BIND_HOST"
        printf "BIND_PORT='%s'\n" "$BIND_PORT"
        printf "TUNNEL_PROTOCOL='%s'\n" "$TUNNEL_PROTOCOL"
        printf "SOCKS_USER='%s'\n" "$SOCKS_USER"
        printf "SOCKS_PASS='%s'\n" "$SOCKS_PASS"
        printf "ALLOW_NO_AUTH='%s'\n" "$ALLOW_NO_AUTH"
    } > "$ENV_FILE" || die "写入 $ENV_FILE 失败"
    chmod 600 "$ENV_FILE" 2>/dev/null || true
    umask "$_old_umask"

    {
        cat <<'YAML'
# Generated by MicroWARP install.sh — edit .env to change settings.
name: microwarp

services:
  microwarp:
YAML
        printf '    image: %s\n' "$IMAGE"
        if [ "$MODE" = "build" ]; then
            printf '%s\n' '    build:' '      context: .' '      dockerfile: Dockerfile'
        fi
        cat <<'YAML'
    container_name: microwarp
    restart: always
    ports:
      - "${BIND_HOST}:${BIND_PORT}:1080"
    cap_add:
      - NET_ADMIN
      - SYS_MODULE
    sysctls:
      - net.ipv4.conf.all.src_valid_mark=1
      - net.ipv6.conf.all.disable_ipv6=0
      - net.ipv6.conf.default.disable_ipv6=0
      - net.ipv6.conf.all.forwarding=1
    environment:
      TUNNEL_PROTOCOL: "${TUNNEL_PROTOCOL}"
      BIND_ADDR: "0.0.0.0"
      BIND_PORT: "1080"
      SOCKS_USER: "${SOCKS_USER}"
      SOCKS_PASS: "${SOCKS_PASS}"
      ALLOW_NO_AUTH: "${ALLOW_NO_AUTH}"
      ENABLE_IPV6: "1"
      MTU: "1280"
      KEEPALIVE: "15"
      MASQUE_PROXY_MODE: "l4-socks"
      GOMEMLIMIT: "512MiB"
      WATCHDOG_ENABLE: "1"
      WATCHDOG_INTERVAL: "30"
      WATCHDOG_RETRY_INTERVAL: "3"
      WATCHDOG_TIMEOUT: "10"
      WATCHDOG_FAIL_THRESHOLD: "3"
      WATCHDOG_STARTUP_GRACE: "20"
      WATCHDOG_TARGET: "https://1.1.1.1/cdn-cgi/trace"
      WATCHDOG_TARGET_V6: "https://[2606:4700:4700::1111]/cdn-cgi/trace"
    logging:
      driver: json-file
      options:
        max-size: "3m"
        max-file: "3"
    volumes:
      - warp-data:/etc/wireguard

volumes:
  warp-data:
YAML
    } > "$COMPOSE_FILE" || die "写入 $COMPOSE_FILE 失败"
}

check_conflict() {
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx 'microwarp'; then
        _proj="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' microwarp 2>/dev/null || true)"
        if [ "$_proj" != "microwarp" ]; then
            die "已存在名为 microwarp 的容器（非本安装器创建）。请先处理：docker rm -f microwarp"
        fi
    fi
}

wait_for_egress() {
    log "等待容器启动并获取出口 IP..."
    _i=0
    while [ "$_i" -lt 90 ]; do
        if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx 'microwarp'; then
            warn "容器未处于运行状态，最近日志："
            docker logs --tail 30 microwarp 2>&1 || true
            return 1
        fi
        _logs="$(docker logs microwarp 2>&1 || true)"
        if printf '%s\n' "$_logs" | grep -q '出口 IP:'; then
            printf '%s\n' "$_logs" | grep '出口 IP:' | tail -n 3
            return 0
        fi
        sleep 1
        _i=$((_i + 1))
    done
    warn "90 秒内未获取到出口 IP，容器仍在后台运行；可稍后查看日志：docker logs -f microwarp"
    return 1
}

print_summary() {
    _client_host="$BIND_HOST"
    case "$_client_host" in
        0.0.0.0) _client_host="127.0.0.1" ;;
    esac
    echo
    log "✅ MicroWARP 安装完成"
    echo "  安装目录 : $INSTALL_DIR"
    echo "  镜像     : $IMAGE（$MODE）"
    echo "  隧道协议 : $TUNNEL_PROTOCOL"
    echo "  监听     : ${BIND_HOST}:${BIND_PORT} -> 容器 1080"
    if [ "$ALLOW_NO_AUTH" = "1" ]; then
        echo "  SOCKS5   : 无认证（ALLOW_NO_AUTH=1）"
        echo "  代理地址 : socks5h://${_client_host}:${BIND_PORT}"
        case "$BIND_HOST" in
            127.0.0.1|'[::1]'|localhost) ;;
            *) warn "监听地址 ${BIND_HOST} 非回环且未启用认证，任何能访问该端口的人都可以使用你的代理！" ;;
        esac
    else
        echo "  SOCKS5   : 用户名 ${SOCKS_USER} / 密码 ${SOCKS_PASS}"
        echo "  代理地址 : socks5h://${_client_host}:${BIND_PORT}（认证：${SOCKS_USER} / ${SOCKS_PASS}）"
    fi
    echo "  配置文件 : $INSTALL_DIR/.env（修改后执行 cd $INSTALL_DIR && docker compose up -d）"
    echo
    echo "常用命令："
    echo "  查看日志 : docker logs -f microwarp"
    echo "  重启     : cd $INSTALL_DIR && docker compose restart"
    echo "  停止     : cd $INSTALL_DIR && docker compose down"
    echo "  卸载     : sh $0 --uninstall        # 追加 --purge 同时删除 WARP 身份数据卷"
    echo
}

# ==========================================
# Main
# ==========================================
check_conflict
write_files
log "安装目录: $INSTALL_DIR（镜像模式: $MODE，镜像: $IMAGE）"
if [ "$MODE" = "build" ]; then
    log "构建本地镜像（首次构建需下载基础镜像与依赖，可能耗时数分钟）..."
    ( cd "$INSTALL_DIR" && $COMPOSE build ) || die "docker compose build 失败"
else
    log "拉取镜像 ${IMAGE}..."
    ( cd "$INSTALL_DIR" && $COMPOSE pull ) || warn "镜像拉取失败，若本地已有同名镜像将直接使用"
fi
log "启动 MicroWARP 容器..."
( cd "$INSTALL_DIR" && $COMPOSE up -d ) || die "docker compose up -d 失败"
wait_for_egress || true
print_summary
