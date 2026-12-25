# MicroWARP 🚀

[![Docker Pulls](https://img.shields.io/badge/docker-ready-blue.svg)](https://github.com/ccbkkb/MicroWARP/packages)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

> *请严格遵守您所在国家和地区的法律法规。任何因违法违规使用本项目而引发的法律纠纷或后果，均与本项目及作者无关。*
>
> *Please strictly comply with the laws and regulations of your country and region. Any legal disputes or consequences arising from illegal use of this project have nothing to do with this project and its authors.*

[English](#english) | [中文说明](#chinese)

### 📊 Performance Comparison

Here is a real-world performance test on a 1C1G (1 vCPU, 1GB RAM) VPS, comparing MicroWARP with the widely used `caomingjun/warp`.

以下是在 1C1G 服务器上的真实运行数据截图对比：

| Metric (指标) | `caomingjun/warp` (Official Daemon) | 🚀 `MicroWARP` (Pure C + Kernel approach) | Improvement (提升) |
| :--- | :--- | :--- | :--- |
| **Image Size**<br>(Docker 镜像体积) | 201 MB | **~15–20 MB** *(含可选 usque)* | 📉 **~-90%** |
| **RAM Usage**<br>(日常内存占用) | ~150 MB | **~800 KiB** WG 默认<br>*(MASQUE 为用户态，更高)* | 📉 **-99.4%** *(WG)* |
| **CPU Overhead**<br>(高并发 CPU 损耗) | High (Userspace App) | **~0.25%** (Kernel Space) | ⚡ **Near Zero** |
| **Core Engine**<br>(底层核心引擎) | Cloudflare `warp-cli` (Rust) | Linux `wg0` + Pure C `microsocks` *(default)*<br>Optional **MASQUE** via `usque` | 🛠️ **Minimalist + Compatible** |
| **IP Stack**<br>(协议栈) | Mostly IPv4-focused | **Dual-stack IPv4 + IPv6** | 🌐 **Native** |
| **Tunnel protocol**<br>(隧道协议) | WireGuard / MASQUE (daemon) | **WireGuard kernel (default)** or **MASQUE userspace** | 🔀 **Selectable** |



> **🔥 Real `docker stats` output:**
> ```text
> CONTAINER ID   NAME       CPU %     MEM USAGE / LIMIT     MEM %     NET I/O           BLOCK I/O
> 2fa58f84c517   warp       0.25%     800KiB / 967.4MiB     0.08%     48.8MB / 39.1MB   238kB / 36.9kB
> ```
> *Yes, you read that right. It processed ~90MB of traffic using only **800 KB** of RAM!* *是的，你没看错。它仅使用了 **800 KB** 的内存，就处理了约 90 MB 的流量！*

---

<a name="english"></a>
## 🇬🇧 English

A minimalist, high-performance Cloudflare WARP SOCKS5 proxy in Docker.
Designed as a lightweight drop-in replacement for standard WARP proxy images (e.g., `caomingjun/warp`).

### 🌟 Why MicroWARP?

Many popular WARP Docker images rely on the official Cloudflare `warp-cli` daemon. This approach typically results in significant memory usage (often **150MB+**) and potential process overhead under high concurrency.

**MicroWARP** is built differently:
1. **Kernel-Level WireGuard (default)**: Instead of the userspace client, it leverages the native Linux `wg0` interface for near-zero CPU overhead.
2. **Optional MASQUE**: Set `TUNNEL_PROTOCOL=masque` to use [usque](https://github.com/Diniboy1123/usque) (CONNECT-IP over HTTP/3). Better when WireGuard UDP is QoS'd/blocked; traffic looks like HTTPS on **UDP/TCP 443**.
3. **MicroSOCKS Engine**: WireGuard path uses pure C `microsocks`; MASQUE path uses `usque` `l4-socks` / `socks`.
4. **Minimal Memory Footprint (WireGuard)**: Runs smoothly on **< 5MB RAM** (often ~800KB). MASQUE is userspace QUIC and needs far more RAM (see below).
5. **Native Dual-Stack**: Full **IPv4 + IPv6** WARP routing on the WireGuard path (`AllowedIPs = 0.0.0.0/0, ::/0`), with IPv6 policy routing for inbound reply paths.
6. **Seamless Tailscale Integration**: On the WireGuard path, restores asymmetric routing for IPv4 (`100.64.0.0/10`) and IPv6 (`fd7a:115c:a1e0::/48`).
7. **Multi-Arch**: Native support for `amd64` and `arm64` (plus `armv7` registration path).


### 🎯 Use Cases
*   **API Routing**: Route crawlers or AI API gateways (like Grok, ChatGPT) through MicroWARP to leverage high-trust Cloudflare IPs.
*   **Outbound Privacy**: Obfuscate your server's real IP by using WARP as your default egress network to prevent direct traceback.
*   **Sidecar Proxy**: Perfectly designed as an ultra-lightweight Docker Sidecar network gateway.
*   **IPv6 Egress**: Reach IPv6-only destinations via Cloudflare WARP when the host has limited or no native IPv6 peering.

### 📦 Quick Start

Map port `1080` and grant `NET_ADMIN` privileges. Create a `docker-compose.yml`:

```yaml
services:
  microwarp:
    image: ghcr.io/ccbkkb/microwarp:latest
    container_name: microwarp
    restart: always
    ports:
      - "127.0.0.1:1080:1080"
    cap_add:
      - NET_ADMIN
      - SYS_MODULE
    sysctls:
      - net.ipv4.conf.all.src_valid_mark=1
      - net.ipv6.conf.all.disable_ipv6=0
      - net.ipv6.conf.default.disable_ipv6=0
      - net.ipv6.conf.all.forwarding=1
    volumes:
      - warp-data:/etc/wireguard

volumes:
  warp-data:
```

Run the container:
```bash
docker compose up -d
```

> **Fail-safe defaults**: the sample mapping publishes only on host loopback (`127.0.0.1:1080:1080`), so the proxy is never exposed publicly. Starting without `SOCKS_USER`/`SOCKS_PASS` is refused unless you explicitly set `ALLOW_NO_AUTH=1`.

### ⚡ One-Click Installer

Run on a Linux server (Ubuntu / Debian / CentOS / Alpine, etc.). `install.sh` installs Docker and Compose v2 automatically when missing, and configures `restart: always` + the egress-IP watchdog.

#### 1. One-line install (recommended — builds from this repo, includes the watchdog)

```bash
curl -fsSL https://codeload.github.com/kaydencevioletvz39-cmd/MicroWARP/tar.gz/refs/heads/main | tar -xz -C /tmp && sudo sh /tmp/MicroWARP-main/install.sh
```

Or with `git`:

```bash
git clone https://github.com/kaydencevioletvz39-cmd/MicroWARP.git
cd MicroWARP
sudo sh install.sh
```

#### 2. Install with custom options

Examples below assume the archive was extracted to `/tmp/MicroWARP-main` (or run `./install.sh` inside a `git clone` checkout):

```bash
# Custom port + credentials
curl -fsSL https://codeload.github.com/kaydencevioletvz39-cmd/MicroWARP/tar.gz/refs/heads/main | tar -xz -C /tmp \
  && sudo sh /tmp/MicroWARP-main/install.sh --port 1081 --user admin --pass 'MyStrongPass-123'

# MASQUE protocol (recommended when WireGuard UDP is QoS'd / blocked or on LXC/OpenVZ)
sudo sh /tmp/MicroWARP-main/install.sh --protocol masque

# Unauthenticated proxy (keep loopback binding; never expose an open proxy)
sudo sh /tmp/MicroWARP-main/install.sh --no-auth

# Expose on all interfaces with authentication (firewall/security group port must be open)
sudo sh /tmp/MicroWARP-main/install.sh --host 0.0.0.0 --port 1080 --user admin --pass 'MyStrongPass-123'

# Use a specific prebuilt image instead of local source build
sudo sh /tmp/MicroWARP-main/install.sh --image ghcr.io/kaydencevioletvz39-cmd/microwarp:latest
```

If you pipe the raw script via curl, pass arguments after `sudo sh -s --` (note: without local sources next to `install.sh`, the default mode pulls an image — specify `--image` explicitly):

```bash
curl -fsSL https://raw.githubusercontent.com/kaydencevioletvz39-cmd/MicroWARP/main/install.sh | sudo sh -s -- --port 1081 --user admin --pass 'MyStrongPass-123'
```

> Without local `Dockerfile` / `entrypoint.sh` next to `install.sh` (e.g. piping the raw script via `curl ... | sudo sh`), the installer defaults to pulling `ghcr.io/ccbkkb/microwarp:latest` (upstream image, without the custom watchdog) unless you pass `--image` or download the repo archive as shown above.

#### 3. Verify it is working

```bash
# Check container status (should become healthy)
docker ps --filter name=microwarp

# View egress IP and watchdog logs
docker logs microwarp 2>&1 | grep -E '出口 IP|看门狗'

# Test SOCKS5 proxy end-to-end (replace user / password / port)
curl -x socks5h://admin:MyStrongPass-123@127.0.0.1:1081 https://1.1.1.1/cdn-cgi/trace
```

You should see `warp=on` and a Cloudflare egress `ip=` that is not your server's real IP. The default mapping binds only to `127.0.0.1` on the host; use an SSH tunnel (`ssh -L 1080:127.0.0.1:1080 root@SERVER_IP`) when connecting from your own computer.

#### 4. Change settings & uninstall

* Configuration lives in `/opt/microwarp/.env` and `/opt/microwarp/docker-compose.yml`. After editing, run `cd /opt/microwarp && docker compose up -d`. Re-running the installer reuses existing credentials, port and protocol.
* Uninstall (keep WARP identity volume): `sudo sh /tmp/MicroWARP-main/install.sh --dir /opt/microwarp --uninstall`. Add `--purge` to also delete the saved WARP account volume.

Options:

| Option | Description |
| :--- | :--- |
| `--dir DIR` | Install directory (default `/opt/microwarp`) |
| `--host ADDR` / `--port PORT` | Host publish address / port (default `127.0.0.1` / `1080`) |
| `--user USER` / `--pass PASS` | Set SOCKS5 credentials explicitly |
| `--no-auth` | Allow unauthenticated SOCKS5 (`ALLOW_NO_AUTH=1`; keep the loopback bind) |
| `--protocol wireguard\|masque` | Tunnel protocol (default `wireguard`) |
| `--image IMAGE` / `--pull` / `--build` | Use a custom image, force pulling the published image, or force a local build |
| `--uninstall [--purge]` | Stop/remove the container and install directory; `--purge` also deletes the WARP identity volume |

The same settings can be passed through `MICROWARP_DIR`, `MICROWARP_HOST`, `MICROWARP_PORT`, `MICROWARP_USER`, `MICROWARP_PASS`, `MICROWARP_NO_AUTH`, `MICROWARP_PROTOCOL` and `MICROWARP_IMAGE`. Re-running the installer keeps the existing credentials, port, protocol and WARP identity. After changing `/opt/microwarp/.env`, apply it with `cd /opt/microwarp && docker compose up -d`.

### ⚙️ Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| **`TUNNEL_PROTOCOL`** | `wireguard` | `wireguard` (kernel, default) or `masque` (usque). Aliases: `wg` / `usque`. |
| `BIND_ADDR` | `0.0.0.0` | SOCKS5 listen address. Use `::` for IPv6 / dual-stack listen. |
| `BIND_PORT` | `1080` | SOCKS5 listen port. |
| `SOCKS_USER` / `SOCKS_PASS` | *(empty)* | Optional SOCKS5 authentication. Both must be set together; starting with neither set is refused. |
| `ALLOW_NO_AUTH` | `0` | Fail-safe opt-in: `1` (or `true`/`yes`/`on`) allows starting without SOCKS credentials (public proxy). |
| `ENABLE_IPV6` | `1` | `1`/`true` = dual-stack WARP; `0` = IPv4-only. |
| `MTU` | `1280` | WireGuard interface MTU. |
| `KEEPALIVE` | `15` | `PersistentKeepalive` seconds (NAT/QoS keep-alive). |
| `ENDPOINT_IP` | *(wgcf default)* | Override **WireGuard** endpoint, e.g. `162.159.192.1:4500` or `[2606:4700:d0::a29f:c001]:4500`. |
| `GH_PROXY` | *(none)* | GitHub download proxy prefix for the `wgcf` binary. |
| `TAILSCALE_CIDR` | `100.64.0.0/10` | IPv4 mesh return-path CIDR restored after WireGuard up. |
| `TAILSCALE_CIDR_V6` | `fd7a:115c:a1e0::/48` | IPv6 mesh return-path CIDR restored after WireGuard up. |
| `MASQUE_PROXY_MODE` | `l4-socks` | `l4-socks` (TCP-only, lighter) or `socks` (full gVisor L3, TCP+UDP, heavier). |
| `MASQUE_HTTP2` | `0` | `1` = TCP/HTTP2 fallback when QUIC is blocked. Requires `MASQUE_PROXY_MODE=socks`. |
| `MASQUE_SNI` | *(empty)* | Optional SNI override (full `socks` only; ignored on `l4-socks`). |
| `MASQUE_MTU` | *(empty)* | Optional usque MTU (full `socks` only). |
| `GOMEMLIMIT` | `512MiB` | Soft cap for Go RSS on the MASQUE path (small VPS). |
| `WARP_JWT` | *(empty)* | Zero Trust team token for MASQUE `usque register`. |
| `WARP_LICENSE` | *(empty)* | Optional WARP+ license (best-effort apply via usque). |
| `USQUE_DEVICE_NAME` | `MicroWARP` | Device name sent during MASQUE registration. |
| `USQUE_CONFIG` | `/etc/wireguard/masque-config.json` | Persisted MASQUE identity (same volume as `wg0.conf`). |
| `MICROWARP_TEST_MODE` | `0` | `1` skips all init (CI / dry-run). |
| `WATCHDOG_ENABLE` | `1` | Egress IP monitor / connectivity watchdog: fetch the Cloudflare trace through the local SOCKS5 proxy, log the egress IP, and auto-restart when it cannot be obtained. `0` disables it. |
| `WATCHDOG_INTERVAL` | `30` | Seconds between probes while healthy (egress IP obtained). |
| `WATCHDOG_RETRY_INTERVAL` | `3` | Seconds between re-fetch attempts when the egress IP cannot be obtained (no network / tunnel down). |
| `WATCHDOG_TIMEOUT` | `10` | Per-probe timeout in seconds. |
| `WATCHDOG_FAIL_THRESHOLD` | `3` | Consecutive failed egress-IP probes before the proxy is terminated to trigger a container restart. |
| `WATCHDOG_STARTUP_GRACE` | `20` | Seconds after proxy start during which failures are treated as tunnel handshake and do not count toward a restart. |
| `WATCHDOG_TARGET` | `https://1.1.1.1/cdn-cgi/trace` | Trace URL fetched through the SOCKS5 proxy; its `ip=` line is the egress IP. |
| `WATCHDOG_TARGET_V6` | `https://[2606:4700:4700::1111]/cdn-cgi/trace` | IPv6 trace URL fetched through SOCKS5 for the IPv6 egress IP (non-fatal when unavailable). |

Example with auth + dual-stack + port hopping (WireGuard):

```yaml
    environment:
      - TUNNEL_PROTOCOL=wireguard
      - BIND_ADDR=0.0.0.0
      - BIND_PORT=1080
      - SOCKS_USER=admin
      - SOCKS_PASS=123456
      - ENABLE_IPV6=1
      - ENDPOINT_IP=162.159.192.1:4500
```

Example MASQUE (anti-block / UDP QoS):

```yaml
    environment:
      - TUNNEL_PROTOCOL=masque
      - MASQUE_PROXY_MODE=l4-socks   # or socks + MASQUE_HTTP2=1 for TCP fallback
      - GOMEMLIMIT=512MiB
      - SOCKS_USER=admin
      - SOCKS_PASS=123456
```

### 🩺 Egress IP Monitor, Connectivity Watchdog & Auto-Restart

MicroWARP ships with a built-in egress-IP monitor / connectivity watchdog, enabled by default. It fetches `WATCHDOG_TARGET` **through the local SOCKS5 proxy** (using `SOCKS_USER`/`SOCKS_PASS` when configured) and reads the egress IP from the Cloudflare trace (`ip=`). The egress IP is logged as soon as it is obtained — at startup, and again whenever it changes.

* **Healthy:** after a successful probe it waits `WATCHDOG_INTERVAL` seconds before the next one. When `ENABLE_IPV6=1`, the IPv6 egress IP is also probed through SOCKS5 (`WATCHDOG_TARGET_V6`) and logged; an IPv6 failure is never fatal.
* **Cannot obtain the egress IP / no network:** it re-fetches every `WATCHDOG_RETRY_INTERVAL` seconds. Until the first success, failures within the first `WATCHDOG_STARTUP_GRACE` seconds after the proxy starts are treated as tunnel handshake and never count toward a restart.
* **Still failing:** after `WATCHDOG_FAIL_THRESHOLD` consecutive failures it terminates the proxy process. The container exits and is recreated by the Docker restart policy, which re-establishes the WireGuard/MASQUE tunnel and re-acquires the egress IP. Any successful probe resets the failure counter.

For example, with the defaults: the egress IP is retried every 3 s right after startup and logged as soon as the tunnel is ready; if the network or tunnel then goes down, the watchdog re-fetches every 3 s and restarts the container after 3 consecutive failures (~9 s).

#### 🛠 Requirements & notes

* **Restart policy required:** keep `restart: always` (or `unless-stopped`) in Compose, or `--restart always` with `docker run`. Without a restart policy the container simply stays stopped after the watchdog fires.
* `docker ps` also shows health via the built-in `HEALTHCHECK`, which runs the same probe (`./entrypoint.sh --healthcheck`). Set `WATCHDOG_ENABLE=0` to disable the watchdog (and the egress-IP monitor) entirely.

### 🔀 WireGuard vs MASQUE

| | **WireGuard (default)** | **MASQUE** |
| :--- | :--- | :--- |
| Engine | Linux kernel `wg0` + `microsocks` | [usque](https://github.com/Diniboy1123/usque) userspace |
| Wire image | UDP 2408 / 4500 (non-standard-ish) | HTTP/3 QUIC **UDP 443** (optional HTTP/2 **TCP 443**) |
| RAM | **~800 KB** | Tens–hundreds of MB (set `GOMEMLIMIT`) |
| Best for | 1C1G VPS, max efficiency | WG blocked/QoSed, captive portals, "looks like HTTPS" |
| Capabilities | Full IP tunnel + dual-stack policy routing | `l4-socks` = TCP only; `socks` = TCP+UDP via gVisor |


> **Identity persistence:** both `wg0.conf` and `masque-config.json` live under `/etc/wireguard`. Always mount the volume — re-registering every restart will hit Cloudflare rate limits.


### 🌐 IPv6 notes

* **WARP tunnel dual-stack** is enabled by default (`ENABLE_IPV6=1`). The entrypoint keeps the IPv6 address from `wgcf` and sets `AllowedIPs = 0.0.0.0/0, ::/0`.
* **Docker host IPv6** must be available for end-to-end IPv6 SOCKS clients. Enable Docker daemon IPv6 if you need published IPv6 ports.
* **SOCKS listen**: default `BIND_ADDR=0.0.0.0` is IPv4-only on the listen socket. Set `BIND_ADDR=::` if clients should connect over IPv6.
* **Disable dual-stack** anytime with `ENABLE_IPV6=0` (useful on hosts where IPv6 breaks `wg-quick`).

### 🚀 Convert to HTTP proxy

The image stays SOCKS-only to remain tiny. Use `gost` (or similar) on the host:

```bash
nohup gost -F=socks5://admin:123456@127.0.0.1:1080 -L=http://127.0.0.1:8081 > /dev/null 2>&1 &
```

*Use `socks5://` (not `socks5h://`) so the host resolves DNS and avoids startup resolve timeouts.*

---

<a name="chinese"></a>
## 🇨🇳 中文说明

一个极简、高性能的 Cloudflare WARP SOCKS5 Docker 代理。
致力于为服务器提供极低资源占用的出口网络解耦方案，现已原生支持 **IPv4 / IPv6 双栈**。

### 🌟 为什么选择 MicroWARP？

市面上大多数 WARP 镜像（例如 `caomingjun/warp`）依赖于 Cloudflare 官方的 `warp-cli` 守护进程。这种方式通常会导致较高的内存占用（约 **150MB+**），且在高并发场景下存在一定的性能瓶颈。

**MicroWARP** 采用了不同的底层架构：
1. **内核级 WireGuard（默认）**：采用 Linux 原生内核态的 `wg0` 接口接管流量，CPU 损耗近乎为零。
2. **可选 MASQUE**：`TUNNEL_PROTOCOL=masque` 时使用 [usque](https://github.com/Diniboy1123/usque)（CONNECT-IP / HTTP/3）。适合 WireGuard UDP 被 QoS/封锁的环境，流量外观接近 **443 HTTPS**。
3. **MicroSOCKS 引擎**：WireGuard 路径使用纯 C `microsocks`；MASQUE 路径使用 usque 的 `l4-socks` / `socks`。
4. **极低内存占用（WireGuard）**：高并发下仍 **< 5MB**（常驻约 800KB）。MASQUE 为用户态 QUIC，内存显著更高（见下表）。
5. **原生双栈**：WireGuard 路径完整保留 IPv6，`AllowedIPs` 含 `0.0.0.0/0` 与 `::/0`，并补齐 IPv6 策略路由。
6. **原生兼容 Tailscale**：WireGuard 路径智能保留 IPv4 / IPv6 回程路由，解决非对称路由黑洞。
7. **多架构支持**：原生支持 `amd64` 与 `arm64`（注册路径亦兼容 `armv7`）。


### 🎯 典型应用场景
**⚠️ 声明：本项目专为服务端 (Server-side) 设计，并非个人电脑本地代理软件。**

1. **API 网络路由**：为服务器上的爬虫或大模型 API 网关（如 Grok / ChatGPT）提供稳定的 Cloudflare 出口 IP。
2. **服务端出口隐私**：挂载 MicroWARP 作为服务器的出站网关，隐藏 VPS 真实 IP，降低遭到溯源扫描的风险。
3. **微服务 Sidecar**：极低的资源占用使其非常适合作为 Docker Sidecar 容器，为特定的后端服务提供独立的网络出口。
4. **IPv6 出口**：在宿主机 IPv6 对等质量不佳时，通过 WARP 访问仅 IPv6 的目标。

### 📦 快速开始

只需映射 `1080` 端口并赋予容器 `NET_ADMIN` 权限。新建一个 `docker-compose.yml`：

```yaml
services:
  microwarp:
    image: ghcr.io/ccbkkb/microwarp:latest
    container_name: microwarp
    restart: always
    ports:
      - "127.0.0.1:1080:1080" # 防呆默认：仅发布到宿主机回环，不暴露公网
    cap_add:
      - NET_ADMIN
      - SYS_MODULE
    sysctls:
      - net.ipv4.conf.all.src_valid_mark=1
      - net.ipv6.conf.all.disable_ipv6=0
      - net.ipv6.conf.default.disable_ipv6=0
      - net.ipv6.conf.all.forwarding=1
    volumes:
      - warp-data:/etc/wireguard # 持久化保存账号凭证

volumes:
  warp-data:
```

启动容器：
```bash
docker compose up -d
```

> **防呆默认**：示例映射仅发布到宿主机回环（`127.0.0.1:1080:1080`），代理不会暴露公网。未配置 `SOCKS_USER`/`SOCKS_PASS` 时会拒绝启动，除非显式设置 `ALLOW_NO_AUTH=1`。

### ⚡ 一键安装脚本

在 Linux 服务器（Ubuntu / Debian / CentOS / Alpine 等）上执行即可。`install.sh` 会自动完成：

1. 未安装 Docker 时自动安装 Docker Engine 与 Docker Compose v2（官方脚本优先，系统软件包 / Compose 插件下载兜底）。
2. 本地有源码（`Dockerfile` + `entrypoint.sh`）时默认本地构建镜像，包含本项目新增的**出口 IP 监测与自动重启看门狗**；生成 `restart: always` 与全套 `WATCHDOG_*` 配置。
3. 生成 `/opt/microwarp/docker-compose.yml` 与 `/opt/microwarp/.env`；默认用户名为 `microwarp`，未指定 `--pass` 时自动生成 20 位随机密码，默认仅监听 `127.0.0.1:1080`。
4. 启动容器并等待出口 IP 获取成功，自动打印出口 IP 与常用管理命令。

#### 一、一行命令安装（推荐，源码构建含看门狗）

直接复制下面这条命令在服务器上执行（自动下载本仓库源码并本地构建，无需手动 git clone）：

```bash
curl -fsSL https://codeload.github.com/kaydencevioletvz39-cmd/MicroWARP/tar.gz/refs/heads/main | tar -xz -C /tmp && sudo sh /tmp/MicroWARP-main/install.sh
```

如果服务器没有 `curl`，也可以用 `wget`：

```bash
wget -qO- https://codeload.github.com/kaydencevioletvz39-cmd/MicroWARP/tar.gz/refs/heads/main | tar -xz -C /tmp && sudo sh /tmp/MicroWARP-main/install.sh
```

或者用 `git clone` 安装（同样默认本地源码构建）：

```bash
git clone https://github.com/kaydencevioletvz39-cmd/MicroWARP.git
cd MicroWARP
sudo sh install.sh
```

> 说明：如果你只是单独下载 `install.sh`（或 `curl ... install.sh | sudo sh`）而没有同目录的 `Dockerfile`、`entrypoint.sh`，脚本默认会拉取上游公开镜像 `ghcr.io/ccbkkb/microwarp:latest`（不含本仓库定制的看门狗逻辑）。需要定制功能时，请用上面的一行命令或 `git clone` 方式，或显式加 `--image` 指定自己构建的镜像。

#### 二、带参数安装（按需选配）

下面示例假设源码已解压到 `/tmp/MicroWARP-main`（也可在 `git clone` 的项目目录里直接运行 `./install.sh`）：

```bash
# 1. 自定义端口 + 指定账号密码
sudo sh /tmp/MicroWARP-main/install.sh --port 1081 --user admin --pass 'MyStrongPass-123'

# 2. MASQUE 协议（UDP 2408/4500 被运营商限速/封锁，或 LXC/OpenVZ 无内核 WireGuard 时推荐）
sudo sh /tmp/MicroWARP-main/install.sh --protocol masque

# 3. 无认证模式（必须保持 127.0.0.1 回环监听，禁止无认证直接暴露公网）
sudo sh /tmp/MicroWARP-main/install.sh --no-auth

# 4. 对外开放代理（需带认证，并放行防火墙 / 云安全组端口）
sudo sh /tmp/MicroWARP-main/install.sh --host 0.0.0.0 --port 1080 --user admin --pass 'MyStrongPass-123'

# 5. 指定自己的镜像（例如本仓库 Release 构建出的 GHCR 镜像），跳过本地编译
sudo sh /tmp/MicroWARP-main/install.sh --image ghcr.io/kaydencevioletvz39-cmd/microwarp:latest
```

如果你是通过管道执行脚本（`curl ... | sudo sh`），传参时要写成 `sudo sh -s -- 参数` 的形式，例如：

```bash
curl -fsSL https://raw.githubusercontent.com/kaydencevioletvz39-cmd/MicroWARP/main/install.sh | sudo sh -s -- --port 1081 --user admin --pass 'MyStrongPass-123'
```

#### 三、安装后验证

```bash
# 1. 查看容器状态（healthy 表示健康检查通过）
docker ps --filter name=microwarp

# 2. 查看出口 IP 与看门狗日志
docker logs microwarp 2>&1 | grep -E '出口 IP|看门狗'

# 3. 测试 SOCKS5 代理连通性与出口 IP（按实际账号、密码、端口替换）
curl -x socks5h://admin:MyStrongPass-123@127.0.0.1:1081 https://1.1.1.1/cdn-cgi/trace
```

正常输出中应看到 `warp=on` 和 Cloudflare 分配的 `ip=`（不再是你 VPS 的真实 IP）。默认只监听宿主机 `127.0.0.1`，如需在自己电脑上使用，建议走 SSH 隧道转发：

```bash
ssh -L 1080:127.0.0.1:1080 root@你的服务器IP
# 然后在本地让浏览器/软件使用 socks5://127.0.0.1:1080
```

#### 四、修改配置与卸载

* **修改配置**：编辑 `/opt/microwarp/.env`（账号、密码、端口、协议），保存后执行：

  ```bash
  cd /opt/microwarp && docker compose up -d
  ```

  重复运行 `install.sh` 会保留原有账号密码、端口、协议和已注册的 WARP 身份。
* **查看实时日志 / 重启 / 停止**：

  ```bash
  docker logs -f microwarp                 # 实时日志
  cd /opt/microwarp && docker compose restart   # 重启
  cd /opt/microwarp && docker compose down      # 停止
  ```

* **卸载（保留 WARP 身份数据卷，方便下次重装复用）**：

  ```bash
  sudo sh /tmp/MicroWARP-main/install.sh --dir /opt/microwarp --uninstall
  ```

* **彻底卸载（连 WARP 身份数据卷一起删除）**：在上面的命令末尾再加 `--purge`。

#### 常用选项一览

| 选项 | 说明 |
| :--- | :--- |
| `--dir DIR` | 安装目录（默认 `/opt/microwarp`） |
| `--host ADDR` / `--port PORT` | 宿主机监听地址 / 端口（默认 `127.0.0.1` / `1080`） |
| `--user USER` / `--pass PASS` | 显式指定 SOCKS5 用户名 / 密码 |
| `--no-auth` | 允许无认证 SOCKS5（`ALLOW_NO_AUTH=1`，建议保持回环监听） |
| `--protocol wireguard\|masque` | 隧道协议（默认 `wireguard`） |
| `--image IMAGE` / `--pull` / `--build` | 使用指定镜像 / 强制拉取公开镜像 / 强制本地源码构建 |
| `--uninstall [--purge]` | 停止并移除容器与安装目录；`--purge` 同时删除 WARP 身份数据卷 |

也可通过 `MICROWARP_DIR`、`MICROWARP_HOST`、`MICROWARP_PORT`、`MICROWARP_USER`、`MICROWARP_PASS`、`MICROWARP_NO_AUTH`、`MICROWARP_PROTOCOL`、`MICROWARP_IMAGE` 环境变量传参。重复运行会复用已有的认证信息、端口、协议与 WARP 身份；修改 `/opt/microwarp/.env` 后执行 `cd /opt/microwarp && docker compose up -d` 生效。

#### 常见问题

* **非 root 登录**：命令前加 `sudo`；纯 root 用户可直接执行。
* **提示 `wg-quick up wg0 失败`**：多见于 LXC / OpenVZ 容器型 VPS 不支持内核 WireGuard，改用 `sudo sh install.sh --protocol masque` 即可。
* **看门狗重启后还是连不上**：`docker logs microwarp` 查看出口探测是否成功；若所在机房对 UDP 限制严重，改用 `--protocol masque`。

### ⚙️ 环境变量一览

| 变量 | 默认值 | 说明 |
| :--- | :--- | :--- |
| **`TUNNEL_PROTOCOL`** | `wireguard` | `wireguard`（内核，默认）或 `masque`（usque）。别名：`wg` / `usque` |
| `BIND_ADDR` | `0.0.0.0` | SOCKS5 监听地址；需要 IPv6 入站时设为 `::` |
| `BIND_PORT` | `1080` | SOCKS5 监听端口 |
| `SOCKS_USER` / `SOCKS_PASS` | 空 | 可选认证；两者必须同时设置。均未设置时拒绝启动 |
| `ALLOW_NO_AUTH` | `0` | 防呆开关：`1` 显式允许以无认证公开模式启动 |
| `ENABLE_IPV6` | `1` | `1` 双栈 / `0` 仅 IPv4 |
| `MTU` | `1280` | WireGuard MTU |
| `KEEPALIVE` | `15` | UDP 心跳秒数，对抗 NAT/QoS |
| `ENDPOINT_IP` | wgcf 默认 | **仅 WireGuard** 自定义节点，如 `162.159.192.1:4500` |
| `GH_PROXY` | 无 | 加速 `wgcf` 二进制下载的 GitHub 代理前缀 |
| `TAILSCALE_CIDR` | `100.64.0.0/10` | IPv4 组网回程网段（WireGuard 路径） |
| `TAILSCALE_CIDR_V6` | `fd7a:115c:a1e0::/48` | IPv6 组网回程网段（WireGuard 路径） |
| `MASQUE_PROXY_MODE` | `l4-socks` | `l4-socks`（仅 TCP，更轻）或 `socks`（gVisor 全栈，更重） |
| `MASQUE_HTTP2` | `0` | `1` = QUIC 不可用时走 TCP/HTTP2；需 `MASQUE_PROXY_MODE=socks` |
| `MASQUE_SNI` | 空 | 可选 SNI（仅 full `socks`；`l4-socks` 忽略） |
| `GOMEMLIMIT` | `512MiB` | MASQUE 路径限制 Go 进程 RSS（小内存 VPS） |
| `WARP_JWT` | 空 | Zero Trust team token（MASQUE 注册） |
| `WARP_LICENSE` | 空 | 可选 WARP+（尽力通过 usque 绑定） |
| `USQUE_DEVICE_NAME` | `MicroWARP` | MASQUE 注册设备名 |
| `USQUE_CONFIG` | `/etc/wireguard/masque-config.json` | MASQUE 身份持久化路径（与 wg 共用 volume） |
| `MICROWARP_TEST_MODE` | `0` | `1` 跳过初始化（CI） |
| `WATCHDOG_ENABLE` | `1` | 出口 IP 监测 / 可连接性看门狗开关：经本地 SOCKS5 探测 Cloudflare trace，打印出口 IP，无法获取时自动重启；`0` 关闭 |
| `WATCHDOG_INTERVAL` | `30` | 正常（已获取出口 IP）时的探测间隔（秒） |
| `WATCHDOG_RETRY_INTERVAL` | `3` | 无法获取出口 IP（无网络 / 隧道断开）时的重新获取间隔（秒） |
| `WATCHDOG_TIMEOUT` | `10` | 单次探测超时（秒） |
| `WATCHDOG_FAIL_THRESHOLD` | `3` | 连续多少次无法获取出口 IP 后终止代理、触发容器重启 |
| `WATCHDOG_STARTUP_GRACE` | `20` | 代理启动后的宽限秒数：期间失败视为隧道握手，不计入重启 |
| `WATCHDOG_TARGET` | `https://1.1.1.1/cdn-cgi/trace` | 经 SOCKS5 访问的 trace 地址，其 `ip=` 行即出口 IP |
| `WATCHDOG_TARGET_V6` | `https://[2606:4700:4700::1111]/cdn-cgi/trace` | 经 SOCKS5 访问的 IPv6 trace 地址，用于打印 IPv6 出口 IP（失败不影响 IPv4） |

进阶示例（WireGuard）：

```yaml
    environment:
      - TUNNEL_PROTOCOL=wireguard
      - BIND_ADDR=0.0.0.0
      - BIND_PORT=1080
      - SOCKS_USER=admin
      - SOCKS_PASS=123456
      - ENABLE_IPV6=1
      # 部分机房对 UDP 2408 有 QoS，可改 4500 提升连通率
      - ENDPOINT_IP=162.159.192.1:4500
      - GH_PROXY=https://github.ednovas.xyz
```

MASQUE 示例（抗封锁 / UDP 被 QoS）：

```yaml
    environment:
      - TUNNEL_PROTOCOL=masque
      - MASQUE_PROXY_MODE=l4-socks
      # 若 UDP/QUIC 也被拦：改 socks + HTTP2
      # - MASQUE_PROXY_MODE=socks
      # - MASQUE_HTTP2=1
      - GOMEMLIMIT=512MiB
      - SOCKS_USER=admin
      - SOCKS_PASS=123456
```

### 🩺 出口 IP 监测、可连接性检测与自动重启

MicroWARP 内置出口 IP 监测 / 连通性看门狗，默认开启。它**通过本地 SOCKS5 代理**访问 `WATCHDOG_TARGET`（已配置 `SOCKS_USER`/`SOCKS_PASS` 时自动携带认证），并从 Cloudflare trace 的 `ip=` 行读取出口 IP。获取到出口 IP 后立即打印日志——启动时一次，之后出口 IP 变化时再次打印。

* **正常**：探测成功后间隔 `WATCHDOG_INTERVAL` 秒再进行下一次探测。`ENABLE_IPV6=1` 时还会经 SOCKS5 探测并打印 IPv6 出口 IP（`WATCHDOG_TARGET_V6`），IPv6 失败不影响 IPv4 出口。
* **无法获取出口 IP / 无网络**：每隔 `WATCHDOG_RETRY_INTERVAL` 秒重新获取。在首次成功之前，代理启动后的前 `WATCHDOG_STARTUP_GRACE` 秒内失败视为隧道握手过程，不计入重启计数。
* **持续失败**：连续 `WATCHDOG_FAIL_THRESHOLD` 次无法获取出口 IP 后，看门狗会终止代理主进程；容器随之退出，由 Docker 重启策略重新创建容器，重新拉起 WireGuard / MASQUE 隧道并重新获取出口 IP。任意一次探测成功都会清零失败计数。

按默认值：启动后每 3 秒重试一次出口 IP，隧道就绪即打印；若之后网络或隧道断开，同样每 3 秒重新获取，连续 3 次失败（约 9 秒）后触发容器重启。

#### 🛠 要求与说明

* **需要重启策略**：Compose 中保持 `restart: always`（或 `unless-stopped`），`docker run` 时加 `--restart always`。没有重启策略时，看门狗触发后容器只会保持停止状态。
* `docker ps` 中的健康状态同样来自内置 `HEALTHCHECK`（执行 `./entrypoint.sh --healthcheck`，与看门狗使用同一探测逻辑）。设置 `WATCHDOG_ENABLE=0` 可完全关闭看门狗（及出口 IP 监测）。

### 🔀 WireGuard 与 MASQUE 怎么选

| | **WireGuard（默认）** | **MASQUE** |
| :--- | :--- | :--- |
| 引擎 | 内核 `wg0` + `microsocks` | [usque](https://github.com/Diniboy1123/usque) 用户态 |
| 流量特征 | UDP 2408 / 4500 | HTTP/3 **UDP 443**（可选 HTTP/2 **TCP 443**） |
| 内存 | **约 800 KB** | 数十～上百 MB（请设 `GOMEMLIMIT`） |
| 适用 | 1C1G、极致省资源 | WG 被封/QoS、需要更像 HTTPS |
| 能力 | 完整 IP 隧道 + 双栈策略路由 | `l4-socks` 仅 TCP；`socks` 经 gVisor 支持 TCP+UDP |


> **务必挂载 volume**：`wg0.conf` 与 `masque-config.json` 都在 `/etc/wireguard`。每次重启重新注册会触发 Cloudflare 限流。


### 🌐 IPv6 说明

* 默认开启双栈（`ENABLE_IPV6=1`），保留 wgcf 配置中的 IPv6 地址，并写入 `AllowedIPs = 0.0.0.0/0, ::/0`。
* 若要让 SOCKS 客户端通过 IPv6 连入，请设置 `BIND_ADDR=::`，并确保 Docker / 宿主机已启用 IPv6。
* 若宿主环境 IPv6 异常导致 `wg-quick` 失败，可设 `ENABLE_IPV6=0` 回退纯 IPv4。
* 入站发布端口的回包路径会通过 IPv4 table 128 / IPv6 table 129 策略路由修复，避免非对称黑洞。

### 🚀 扩展用法：转换为 HTTP 代理

基于 Unix 哲学，底层镜像未内置 HTTP 解析引擎以维持极限轻量化。如需 HTTP 代理，推荐使用 `gost` 进行本地转换：

```bash
nohup gost -F=socks5://admin:123456@127.0.0.1:1080 -L=http://127.0.0.1:8081 > /dev/null 2>&1 &
```

*注：请务必使用 `socks5://`（而非 `socks5h://`）以由宿主机处理 DNS 解析，避免启动时的解析超时问题。*

---

### 🔧 相对旧版的主要修复（重构摘要）

* **IPv6 不再被强行剥离**：旧版会删除全部 `Address`/`AllowedIPs` 后只写回 IPv4。
* **错误处理**：`set -eu`、下载重试、GitHub API 失败回退版本、`wg-quick` 失败时打印诊断而非静默成功。
* **配置清洗更安全**：按字段精确删除并重建，避免 BusyBox `sed` 误伤。
* **策略路由双栈**：IPv4 table 128 + IPv6 table 129；Tailscale IPv6 ULA 回程同步恢复。
* **注册流程隔离**：`wgcf` 在临时目录执行，阅后即焚，避免污染工作目录。
* **镜像依赖补齐**：`ip6tables`、`ca-certificates`、`openresolv`；基础镜像固定 `alpine:3.21`。
* **可选 MASQUE**：镜像内置 [usque](https://github.com/Diniboy1123/usque)；`TUNNEL_PROTOCOL=masque` 走 CONNECT-IP，默认仍为内核 WireGuard。
* **出口 IP 监测与自动重新获取**：看门狗经 SOCKS5 端到端访问 Cloudflare trace，启动后即重试直至获取到出口 IP 并打印（变化时重新打印）；无法获取 / 无网络时快速重试，连续失败达阈值自动终止进程，由 Docker 重启策略重建隧道并重新获取出口 IP；`docker ps` 同步提供健康状态。

### 🙏 致谢

* [ViRb3/wgcf](https://github.com/ViRb3/wgcf) — WireGuard 账号注册
* [rofl0r/microsocks](https://github.com/rofl0r/microsocks) — 极简 SOCKS5
* [Diniboy1123/usque](https://github.com/Diniboy1123/usque) — 开源 WARP MASQUE / CONNECT-IP 客户端


---

*特别鸣谢 __LinuxDo__ 社区* ❤️

---

## Star History

<a href="https://www.star-history.com/?repos=ccbkkb%2FMicroWARP&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=ccbkkb/MicroWARP&type=date&theme=dark&legend=top-left&sealed_token=JME1c1aIZp14FCkPGzzhIB7DsV04xEr3shE9bji6mkubvMaTvxspE_mzaUJ6ZeGWapxjMO1mTsRDj3VlLdwvv_VkciZTSPj4xKwaiPzsZD5--63fHWkJrQ" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=ccbkkb/MicroWARP&type=date&legend=top-left&sealed_token=JME1c1aIZp14FCkPGzzhIB7DsV04xEr3shE9bji6mkubvMaTvxspE_mzaUJ6ZeGWapxjMO1mTsRDj3VlLdwvv_VkciZTSPj4xKwaiPzsZD5--63fHWkJrQ" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=ccbkkb/MicroWARP&type=date&legend=top-left&sealed_token=JME1c1aIZp14FCkPGzzhIB7DsV04xEr3shE9bji6mkubvMaTvxspE_mzaUJ6ZeGWapxjMO1mTsRDj3VlLdwvv_VkciZTSPj4xKwaiPzsZD5--63fHWkJrQ" />
 </picture>
</a>
