# 构建、测试与 Steam 创意工坊

## 构建 0.0.6 候选版

普通玩家只需安装模组及其前置依赖。以下流程供开发者使用，适用于 Windows x64、Python 3.11 和 Lua 5.4。访客页测试需要支持 Node.js 内置测试框架的新版 Node.js。

在项目目录中运行下列命令。可选的 `MORECLEVERPALS_DARN_SCRIPTS` 应指向可信的 DarnMenu 脚本目录。设置后，构建流程会在临时目录内调用原版脚本验证菜单读写。未设置时仅运行十套自带 Lua 测试。

```powershell
python -m pip install "lupa==2.9" -r host/build-requirements.txt
$env:MORECLEVERPALS_DARN_SCRIPTS = 'F:\SteamLibrary\steamapps\workshop\content\1623730\3769456391\Scripts'
python -B tests/build_update_test.py
python -B tools/build.py
python -B tools/build_host.py
node --test tests/web-room.mjs tests/web-ui.mjs
```

游戏端构建核对版本、依赖、图标、许可证、双语文案和脚本清单。源码快照仅包含游戏包源文件及 [tools/source-files.txt](../tools/source-files.txt) 列出的文件。新增公开文件时请同步更新清单。Windows 工具构建会先运行发布逻辑、GitHub CLI 和本机设置测试，再执行打包后的程序自检。以上命令不安装或上传模组。

| 路径 | 用途 |
| --- | --- |
| `dist/MoreCleverPals/` | 游戏端目录，仅含 Info.json、thumbnail.png 及 Scripts。入口脚本附有完整许可证。 |
| `dist/MoreCleverPals-0.0.6.zip` | 本地测试安装包，顶层为数字目录 `2004404690`。 |
| `dist/MoreCleverPals-0.0.6-source.zip` | 源码、文档、图片、测试与构建工具。 |
| `dist/MoreCleverPalsHost-0.0.6-win-x64.zip` | 独立的 Windows 房主工具、使用说明和许可文件。 |
| `dist/MoreCleverPals.example.ini` | 由源码默认值生成的示例配置。 |
| `dist/SHA256SUMS.txt` | 游戏包和源码快照的校验值。 |

本地十位数字目录沿用 [Pocketpair 官方上传器本地创建逻辑](https://github.com/pocketpairjp/PalworldModUploader/blob/ebdf1dae73cc766a9dbdad2ea95c8fd36bb7cc17/PalworldModUploader/MainWindow.xaml.cs#L767-L789)。本项目仅生成一次本地随机值以便复用，发布时应使用 Steam 实际分配的 ID。需要给全新的本地目录放置测试包时，使用下方可选命令。它会检查前置和当前启用列表，拒绝覆盖不同内容的既有目录。不会启用模组或向 Steam 上传。

```powershell
python tools/build.py --stage 'F:\SteamLibrary\steamapps\workshop\content\1623730'
```

常规构建直接使用 `src/thumbnail.png`。替换时应保持 512×512 像素的 PNG 格式，文件小于 1 MiB。

已有测试包从旧版更新时运行 `python tools/build.py --update-local 'F:\SteamLibrary\steamapps\workshop\content\1623730'`。工具核对旧 ZIP 和本地文件，先备份到 `backups/`，再更新数字目录中的源文件。入口和版本清单最后替换，失败时尝试恢复。游戏会在下次启动部署新版。使用 `python -B tests/build_update_test.py -v` 可在临时目录验证更新和回滚。

## 更新已发布的工坊条目

[MoreCleverPals](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983) 已于 2026-12-26 公开。沿用 [Steam 发布记录](../workshop/SteamItem.json) 中的物品 ID `3863349983`。本地测试目录 `2004404690` 仅供开发。请更新已有条目，避免重复创建。安装时仅保留一个启用版本。[0.0.4 介绍](../workshop/0.0.4/)与工坊当前版本对应，`workshop/` 顶层文案供候选版发布时使用。

1. 保留 `PackageName`，同步更新 Info.json、启动日志、工坊文案和开发日志的版本。根据[官方加载规则](https://github.com/pocketpairjp/PalworldModUploader/blob/main/PalworldModUploader/docs/en/04-Tech.md)，代码更新需递增版本。完成构建和[实机检查](acceptance.md)。
2. 获得更新授权后，使用 [Palworld Mod Uploader](https://github.com/pocketpairjp/PalworldModUploader/blob/main/PalworldModUploader/docs/en/03-ModUploader.md) 或其随附的 Steamworks 接口，核对现有条目的 ID、标题及所有权。上传目录使用 `dist/MoreCleverPals` 中的 Info.json、thumbnail.png 和 Scripts。保留上传器已有的本地元数据，勿上传开发快照、发布记录、前置模组、个人配置或存档。
3. 更新[中文](../workshop/zh-CN.txt)和 [English](../workshop/en.txt) 介绍、预览图及变更说明。核对必需物品 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) 和 [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391)。从 Steam 读回可见性、内容大小、前置和双语文案，确认访客页面可访问，再更新发布记录。
4. 使用 Steamworks 设置本地化文案时，选好语言后在同一次更新中同时提交 `SetItemTitle` 和 `SetItemDescription`。0.0.4 发布时仅设置简中介绍曾使简中标题为空，已补齐。检查两种语言的页面标题、正文、订阅按钮和[更新说明](https://steamcommunity.com/sharedfiles/filedetails/changelog/3863349983)。

## 卸载与配置

请先停止邀请码分享，再关闭游戏内的模组总开关。返回世界并等待临时设置恢复，随后在模组管理中停用并按提示重启。已有的食物消耗和正常搬运结果不会回滚。主配置在 `UE4SS\Mods\shared\MoreCleverPals.ini`。保留该文件即可沿用原有偏好。如需清除房主工具配置，请使用「清除保存」。请保留其他模组共用的 `DarnMenu_schema_index.lua` 和 `shared` 文件夹。
