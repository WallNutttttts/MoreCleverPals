# MoreCleverPals 0.0.5 · 合作邀请码 / Co-op invites

[下载安装包](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5) · [访客页](https://wallnutttttts.github.io/MoreCleverPals/) · [项目](https://github.com/WallNutttttts/MoreCleverPals)

**房主用 Windows 工具，朋友用浏览器。** 这是合作房主预览功能，默认关闭。已用模拟房间验证加解密。本版本游戏的联机接口还需实机确认。进食、搬运和坐标都可以离线独立使用。

## 房主首次设置

1. 安装并启用 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587)、[DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391) 和 MoreCleverPals **0.0.5**。若工坊仍为旧版，退出游戏并停用同名订阅版，把模组 ZIP 中的数字目录放在 Steam 库的 `steamapps/workshop/content/1623730/` 下，只保留一个 MoreCleverPals。已有同名本地包请先移出目录备份。启动游戏，在模组管理中勾选，按提示重启并进入世界一次。
2. 在 GitHub [新建自己的公开仓库](https://github.com/new?name=pal-room)，例如 `pal-room`。选 **Public**，勾选 **Add README**，不需要启用 Pages。仅用于房间状态，每次发布都会在默认分支写入一次 `mcp-room.json`。不要用正在开发的仓库。每个房间只运行一个发布工具。
3. [创建精细粒度个人令牌](https://github.com/settings/personal-access-tokens/new)。设置有效期，资源所有者选自己，**Only select repositories** 只选刚建的仓库。添加 **Contents → Read and write**，保留 GitHub 自动附带的 Metadata 读取权限即可。将令牌直接填入工具，切勿发给访客、贴到网页或写入模组配置。[GitHub 文件权限说明](https://docs.github.com/en/rest/repos/contents#create-or-update-file-contents)
4. 解压 Windows 工具并运行 `MoreCleverPalsHost.exe`。检查自动找到的 Steam 目录，末尾应为 `Palworld/Mods/NativeMods/UE4SS/Mods/shared`，其中已有 `MoreCleverPals.ini`。填写 `用户名/仓库名` 和令牌。建议保留自动生成的随机口令。点「查看口令」后可选中复制，15 秒后重新遮挡。需要下次沿用时，勾选记住设置。否则请自行保管口令，重开工具时会生成新口令。
5. 在合作世界中打开 **Esc → Darn Mod Options → MoreCleverPals → 邀请码分享**，开启「允许读取邀请码」，点 **Apply** 并恢复游戏。工具中点「开始分享」，保持运行。看到「已加密上传」再把访客链接和口令分别私发给朋友。网页和聊天都不需要 GitHub 令牌。

## 以后开房

每次开工具都要点「开始分享」。换码会提前更新，常规更新间隔在游戏中设为 1–60 分钟，默认 3 分钟。朋友打开收藏的完整链接，在网页输入口令并复制邀请码。网页可见时每 90 秒检查一次，也能手动刷新。多位访客共用同一网络时可能触发 GitHub 限流。

点「停止分享」或正常退出工具会尝试写入离线状态。关闭模组开关、离开世界或游戏心跳消失后，工具也会标记下线。断电、断网或工具被强行关闭时，网页在最后一次更新后 **两倍间隔再加 90 秒** 隐藏旧码，默认 7 分 30 秒。这个时间控制网页显示，不能撤销已被复制的游戏邀请码。需要撤销时请在游戏内结束旧会话并更换口令。

## 数据与隐私

- 房间链接只含公开仓库名。数据仓库公开保留密文、历史版本、上线时间和更新频率。无口令者可以下载密文。请使用随机口令，避免重复使用账号密码。口令泄露可能暴露历史版本。只在可信的访客网页输入口令。
- 游戏只在房主开启授权、处于合作房间且工具正在请求时输出临时明文文件 `MoreCleverPals.invite`。同机其他模组和能读取该目录的用户也可能看到它。工具拒绝超过 15 秒的状态。正常退出会尝试清理，崩溃后可能残留，重启模组会再次清理。不要分享整个 shared 目录。
- 工具使用随机盐和随机 IV，采用 PBKDF2-HMAC-SHA256 600,000 轮和 AES-256-GCM。加密内容只有邀请码、更新时间和过期时间。口令不会发给 GitHub。令牌只用于向 GitHub API 认证。自愿保存的本机设置通过 [Windows DPAPI](https://learn.microsoft.com/en-us/windows/win32/api/dpapi/nf-dpapi-cryptprotectdata) 保护，位于 `%LOCALAPPDATA%\MoreCleverPals\host.dat`。同一 Windows 用户下的程序仍可能解密。停止后点击「清除保存」可移除，令牌另在 GitHub 撤销。
- 一直等待时请确认已进入合作世界、本机是房主、总开关和邀请码开关均已启用、游戏版本及目录正确。查看 UE4SS 日志中是否有 `Invite: session data unavailable` 或 `Invite: local handoff unavailable`，反馈时只发错误类型。令牌失效或无权限时检查到期时间、仓库范围和 Contents 写权限。访客页报时间错误时先校准系统时钟。
- 这是社区工具，与游戏厂商无隶属关系。Windows 预览包未签名。可从源码运行。

## English

**Hosts** need Windows Steam, UE4SS 4.0, DarnMenu and MoreCleverPals 0.0.5. Keep just one mod copy. For manual installation, exit the game, back up any old local package and extract the mod ZIP’s numeric folder to `steamapps/workshop/content/1623730/`. Enable it, restart when prompted and enter a world once.

1. [Create a separate public repository](https://github.com/new?name=pal-room) with a README. No Pages setup is needed. [Create a fine-grained token](https://github.com/settings/personal-access-tokens/new) limited to that repository with **Contents → Read and write**. Use an expiration date.
2. Extract the Windows helper. Start `MoreCleverPalsHost.exe`, verify the shared folder, enter `owner/repo` and the token, and keep the generated random passphrase. Remembering settings is optional and uses Windows DPAPI for the current account. Otherwise save the passphrase yourself. A new one is generated on each launch.
3. Host a co-op world. Enable **Esc → Darn Mod Options → MoreCleverPals → Invite code sharing → Allow invite code access**. Apply and resume play. Click **Start sharing** in the helper and leave it open. Wait for a successful upload. Send the fixed guest link and the passphrase separately. Keep the GitHub token private.
4. **Guests** open the link, enter the passphrase locally and copy the code. No account or installation required. The visible page checks every 90 seconds. Hosts can adjust the upload interval in game from 1 to 60 minutes (default 3). A code change triggers an early upload.

The mod writes a temporary plaintext file in the shared folder while sharing. A crash can leave a stale file. The helper ignores samples older than 15 seconds. Each update commits encrypted data to the public repository. Timestamps and encrypted history remain visible. Use a unique random passphrase. Stop sharing before exiting. After an interrupted connection the page hides the code after two intervals plus 90 seconds (7m 30s by default). This cannot revoke previously copied invites. End the session in game to invalidate the old room. The Windows preview is unsigned. Live game capture still needs host testing.

design by wallNutttttts and GPT-6.3 Astra Ultra
