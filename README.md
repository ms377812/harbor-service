# Render deploy (public-repo safe)

常驻容器：Mihomo（用户态 OpenVPN 出口 + VLESS/WS 入站）+ Caddy（路径路由、订阅 feed、封面页）+ refresh（每 45 分钟拉 VPN Gate 公开池热更新）。四国 JP/KR/US/CA，某国池为空时该节点先不可用，refresh 自动补。

## 安全模型
- 仓库内无密钥：UUID 与 feed token 只在运行时环境变量 `VLESS_UUID`、`FEED_TOKEN` 注入，`start.sh` 渲染模板配置。
- 二进制构建期从官方 release 下载并校验 SHA：Mihomo v1.19.33 linux-amd64-compatible（gVisor，SHA256 校验）、Caddy v2.11.9（SHA512 校验）；refresh 由 Go 官方镜像源码编译。
- 种子构建期从 VPN Gate 公开列表镜像生成，失败不阻断构建，运行时 refresh 补齐。

## Render 部署参数
- Web Service，Docker，Free plan，Region 选 Singapore（免费层可选性以控制台为准）。
- Health check path：`/`
- 环境变量：`VLESS_UUID`、`FEED_TOKEN`（必填，控制台填，不进仓库）；`FEED_SOURCE`、`FIRST_REFRESH_DELAY` 见 render.yaml；`PORT` 由 Render 注入；订阅域名自动取 `RENDER_EXTERNAL_HOSTNAME`，自定义域名时设 `PUBLIC_DOMAIN`。
- 用 Blueprint：把本目录推到 GitHub 仓库，在 Render 选 New Blueprint Instance 指向仓库即可；或手动建 Web Service 选 Docker 并逐项填上表。

## 已知限制（免费层）
- 15 分钟无入站访问休眠，唤醒约 1 分钟；出站流量 5GB/月量级（以官方现行页为准）。
- 定位是第三线兜底，不承载主账号流量。
