# 合作邀请码分享 · 0.0.6 候选版

[项目说明](https://github.com/WallNutttttts/MoreCleverPals) · [访客页面](https://wallnutttttts.github.io/MoreCleverPals/) · [English](#english)

本功能默认关闭，仅供合作模式房主使用。Steam 工坊版 0.0.4 未包含此功能。[0.0.5 预览包](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5) 使用 GitHub 令牌和长口令。下文介绍 0.0.6 候选版，Windows 房主工具尚未签名。进食、搬运和坐标功能可独立使用。

## 房主首次设置

1. 安装 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587)、[DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391) 以及支持邀请码的 MoreCleverPals。仅启用一份同名模组，按游戏提示重启并进入世界一次。
2. [新建独立的公开仓库](https://github.com/new?name=pal-room)，选择 **Public** 并添加 README，建议命名为 `pal-room`。无需配置 Pages。工具在默认分支更新 `mcp-room.json`，每个房间请使用独立仓库，并仅运行一个发布实例。
3. 运行 `MoreCleverPalsHost.exe`。确认目录以 `Palworld/Mods/NativeMods/UE4SS/Mods/shared` 结尾，且包含 `MoreCleverPals.ini`。填写 `用户名/仓库名` 并选择一种授权方式。
   - **本机登录**。使用安装在 Windows 标准位置的 GitHub CLI，登录仓库所有者的账号。此模式仅支持该账号名下的 `pal-room`。
   - **令牌**。在 GitHub [创建精细粒度个人令牌](https://github.com/settings/personal-access-tokens/new)，设置有效期，在 **Only select repositories** 中仅选该数据仓库，授予 **Contents → Read and write**。令牌仅填入房主工具。[GitHub 文件权限说明](https://docs.github.com/en/rest/repos/contents#create-or-update-file-contents)
4. 工具默认生成六位数字口令，允许前导零和重复数字，兼容原有的 16 位及以上长口令。选择「查看口令」后可查看 15 秒。选择「保存配置」或启用自动保存，便于下次直接使用。
5. 进入合作世界，打开 **Esc → Darn Mod Options → MoreCleverPals → 邀请码分享**，开启「允许读取邀请码」，选择 **Apply** 并返回游戏。默认更新间隔为 3 分钟，可设为 1 至 60 分钟。邀请码变更后会提前更新。

## 开始与停止分享

每次启动工具后，选择「开始分享」并保持工具运行。确认界面显示上次加密上传时间，再将完整访客链接和房间口令分开发送给受邀玩家。链接末尾的 `#用户名/仓库名` 用于定位房间。访客无需登录 GitHub 或安装程序。

访客打开链接，输入房间口令，在浏览器内解密并复制邀请码。页面处于前台时通常每 90 秒检查一次。多人共用同一网络可能触发 GitHub 限流。遇到远程状态冲突时，请先核对发布设备，避免两台电脑同时更新一个房间。

退出前选择「停止分享」。若无法提交离线状态，页面会在上次更新后的两个更新周期加 90 秒时隐藏邀请码，默认共 7 分 30 秒。停止分享、修改口令和页面过期均不能撤销已经复制的邀请码。需要关闭原房间时，请在游戏内结束该联机会话。

## 数据与隐私

- 房主工具将设置保存在 `%LOCALAPPDATA%\MoreCleverPals\settings.ini`。目录、仓库名和授权方式可见，口令与可选令牌通过 Windows 当前用户的 DPAPI 保护。工具可读取旧版 `host.dat`。取消自动保存不会清除已保存的数据，请使用「清除保存」。
- 分享期间，模组会在上述 shared 目录短暂写入明文 `MoreCleverPals.invite`。工具只接受最近 15 秒内的有效数据。异常退出可能留下文件，分享日志或目录前请检查。访客复制的邀请码也可能保留在剪贴板内。
- 工具使用 PBKDF2-HMAC-SHA256 和 AES-256-GCM 在本机处理房间数据。公开仓库会保留加密历史与提交时间。六位数字口令的保护能力有限，仅适合临时游戏房间。请勿复用账号密码，切勿向访客提供 GitHub 令牌。

## English

Invite sharing is optional and disabled by default. The Steam Workshop build (0.0.4) does not include it. The original 0.0.5 preview requires a token and a long passphrase. The following instructions cover the unsigned 0.0.6 Windows candidate.

1. Enable UE4SS 4.0, DarnMenu and one invite-capable copy of MoreCleverPals. Restart and enter a world once.
2. [Create a separate public repository](https://github.com/new?name=pal-room) with a README for each room. Use one publisher per repository. The helper updates `mcp-room.json` on its default branch. Pages is unnecessary.
3. Open `MoreCleverPalsHost.exe`, verify the `UE4SS/Mods/shared` folder and enter `owner/repository`. Use GitHub CLI while signed in as the owner of `owner/pal-room`, or [create a fine-grained token](https://github.com/settings/personal-access-tokens/new) limited to the selected repository with **Contents → Read and write**. Never send the token to guests.
4. Save the generated six-digit PIN or use an existing passphrase of at least 16 characters. Leading zeros and repeated digits are allowed. Windows DPAPI protects saved credentials in `%LOCALAPPDATA%\MoreCleverPals\settings.ini` for the current user. The path, repository and sign-in mode remain visible. Use **Forget** to remove saved settings.
5. Host a co-op world. Enable **Esc → Darn Mod Options → MoreCleverPals → Invite code sharing → Allow invite code access**, select **Apply** and resume play. The interval is 1–60 minutes, with a default of 3 minutes. New codes trigger an earlier update.
6. Select **Start sharing** each time and leave the helper running. After the first successful upload, send the full link and PIN separately. Guests enter the PIN in their browser and copy the code. No installation or GitHub account is required. The visible page normally checks every 90 seconds.

Select **Stop sharing** before closing. If the offline update fails, the page hides the code after two intervals plus 90 seconds (7 minutes 30 seconds by default). This cannot revoke copied codes. End the co-op session in the game to close the room.

A temporary plaintext `MoreCleverPals.invite` file can remain after a crash. The helper ignores samples older than 15 seconds. GitHub retains public encrypted history and timestamps. A six-digit PIN offers limited protection and is intended only for short-lived game rooms. Avoid reusing passwords. Copied codes may remain on the clipboard.

design by wallNutttttts and GPT-6.3 Astra Ultra
