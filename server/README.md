# Glass Music 更新服务器部署包

用你自己的服务器（阿里云 ECS 等）给 Glass Music 提供「检查更新 + 本地下载 IPA」。App 内置了默认服务器地址，部署好下面这套后，检查更新与下载都走你的服务器，不再依赖 GitHub。

> 当前 App（2.1.7+）内置默认更新服务器：`http://8.163.69.242/glassmusic/update.json`。需要在服务器上完成下面的部署并放行 80 端口；2.1.9 起设置里不再提供地址修改，App 固定请求这台服务器，不可用时自动回退 GitHub Releases。打 `v*` 标签后 IPA 工作流会自动把安装包上传到这里并刷新 `update.json`（需要仓库 Secret `GLASSMUSIC_SSH_KEY`，见根目录 README）。

## 文件

| 文件 | 用途 |
|---|---|
| `publish_update.py` | 扫描目录里的 `GlassMusic-*-unsigned.ipa`，自动读取版本/构建号，生成 `update.json` |
| `nginx-glassmusic.conf` | nginx 站点配置示例（静态文件 + 禁止缓存 JSON） |
| `notes.txt.example` | 更新说明示例，复制为 `notes.txt` 后修改 |

## 快速部署（阿里云 ECS，以 Ubuntu 为例）

1. 通过 SSH 登录服务器（用你自己的阿里云账号 / 密钥，不需要把密码给任何人）。

2. 安装 nginx 与 python3：

   ```bash
   sudo apt update && sudo apt install -y nginx python3
   ```

   Alibaba Cloud Linux / CentOS 用：

   ```bash
   sudo yum install -y nginx python3
   ```

3. 创建站点目录，把 IPA 和本部署包里的文件传上去（本地电脑执行，IP 换成你的公网 IP）：

   ```bash
   scp GlassMusic-63-unsigned.ipa root@<公网IP>:/tmp/
   scp publish_update.py nginx-glassmusic.conf root@<公网IP>:/tmp/
   ```

   登录服务器后：

   ```bash
   # 注意是两层 glassmusic：nginx 示例是 root /var/www/glassmusic + location /glassmusic/，
   # 所以 URL /glassmusic/update.json 对应磁盘上的 /var/www/glassmusic/glassmusic/update.json。
   # 少一层会传成功但公网仍是旧包（update.json 404 或指向旧版本）。
   sudo mkdir -p /var/www/glassmusic/glassmusic
   sudo mv /tmp/GlassMusic-63-unsigned.ipa /var/www/glassmusic/glassmusic/
   sudo cp /tmp/publish_update.py /var/www/glassmusic/glassmusic/
   ```

4. 生成 `update.json`（把 `BASE_URL` 换成你的公网地址；如果用域名就写域名）：

   ```bash
   cd /var/www/glassmusic/glassmusic
   sudo python3 publish_update.py \
     --dir /var/www/glassmusic/glassmusic \
     --base-url http://<公网IP>/glassmusic \
     --notes "修复若干问题"
   ```

   脚本会输出类似 `wrote /var/www/glassmusic/glassmusic/update.json: version=2.1.6 build=63 ...`。
   传完用 `curl http://<公网IP>/glassmusic/update.json` 确认 `version`/`build` 已是新值。

5. 配置 nginx：

   ```bash
   sudo cp /tmp/nginx-glassmusic.conf /etc/nginx/conf.d/glassmusic.conf
   sudo sed -i 's/your-server-ip-or-domain/<公网IP或域名>/g' /etc/nginx/conf.d/glassmusic.conf
   sudo nginx -t && sudo systemctl enable --now nginx && sudo systemctl reload nginx
   ```

6. 在阿里云控制台 → ECS 实例 → 安全组 → 入方向，放行 TCP 80（若以后上 HTTPS 再放行 443）。

7. 验证：

   ```bash
   curl http://<公网IP>/glassmusic/update.json
   curl -I http://<公网IP>/glassmusic/GlassMusic-63-unsigned.ipa
   ```

8. 验证：App 里「我的 → 设置 → 检查更新」应能看到当前版本；App 启动 2.5 秒后也会自动请求这台服务器。

## 以后发新版

日常发版走自动流程：在仓库打 `v*` 标签 → IPA 工作流构建、发布 Release，并通过 SSH（仓库 Secret `GLASSMUSIC_SSH_KEY`）自动把安装包上传到 `/var/www/glassmusic/glassmusic/`、重新生成 `update.json`。手动更新（脚本兜底）步骤：

1. 把新的 `GlassMusic-<构建号>-unsigned.ipa` 上传到 `/var/www/glassmusic/glassmusic/`（与 `update.json` 同目录）；
2. 重新执行第 4 步的 `publish_update.py`（也可加 `--notes-file notes.txt` 写更新说明）；
3. App 里「检查更新」即可看到新版本并本地下载，下载完成会弹出系统分享面板。

> 建议用脚本更新 `update.json` 而不是手改：脚本从 IPA 的 Info.plist 读取真实版本与构建号，避免版本/构建号写错导致 App 判断为已是最新。

## 关于域名与备案

- 直接用 `http://<公网IP>` 访问通常不需要域名；
- 如果使用域名并且服务器在中国大陆，80/443 端口对外提供网页服务需要 ICP 备案；未备案可先用 IP，或在安全组放行一个非 80 端口（例如 8080）并把地址写成 `http://<公网IP>:8080/glassmusic/update.json`；
- 需要 HTTPS 时，备案域名可用 `sudo apt install -y certbot python3-certbot-nginx && sudo certbot --nginx -d 你的域名`，之后 App 里改用 `https://` 地址。

## App 端 JSON 格式（脚本自动生成）

```json
{
  "version": "2.1.6",
  "build": 63,
  "name": "Glass Music 2.1.6",
  "ipa_url": "http://<公网IP>/glassmusic/GlassMusic-63-unsigned.ipa",
  "ipa_name": "GlassMusic-63-unsigned.ipa",
  "notes": "修复若干问题"
}
```

App 同时兼容 GitHub Releases 格式（`tag_name` + `assets`）或 Releases 数组；这里用简化格式即可。

## Android 更新（android.json）

Android（Flutter）客户端使用独立的 `android.json`，与 iOS 的 `update.json` 互不影响。App 内置固定地址：`http://8.163.69.242/glassmusic/android.json`，失败时回退 GitHub Releases 的 `.apk` 资产。

- 发布脚本：`publish_android_update.py`，由 `.github/workflows/android.yml` 在打 tag 或手动部署时调用。
- 工作流会把 APK 和 `android.json` 上传到 `/var/www/glassmusic/glassmusic/`，并重新计算 SHA-256 与文件大小。
- nginx 需要允许 `.apk`（`application/vnd.android.package-archive`）；示例配置已加入对应 location。若服务器上用的是旧配置，需要手动更新 nginx 配置并 `nginx -t && systemctl reload nginx`。
- `android.json` 格式：

```json
{
  "version": "0.1.11",
  "build": 270,
  "name": "GlassMusicv0.1.11",
  "apk_url": "http://8.163.69.242/glassmusic/GlassMusicAndroid-v0.1.11-270.apk",
  "apk_name": "GlassMusicAndroid-v0.1.11-270.apk",
  "sha256": "…",
  "size": 12345678,
  "min_sdk": 24,
  "notes": "…"
}
```

手动发布示例：

```bash
python3 publish_android_update.py \
  --dir /var/www/glassmusic/glassmusic \
  --base-url http://8.163.69.242/glassmusic \
  --version 0.1.11 --build 270 \
  --apk GlassMusicAndroid-v0.1.11-270.apk \
  --notes "Android MVP"
```

验证：`curl -fsS http://8.163.69.242/glassmusic/android.json` 与 `curl -I http://8.163.69.242/glassmusic/GlassMusicAndroid-*.apk`。

> Android 正式包需要仓库 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`；说明见 `flutter/README.md`。未配置时 tag 发布会在签名步骤失败，不会覆盖更新服务器上的 `android.json`。
