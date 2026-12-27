# 构建、测试与 Steam 创意工坊

## 构建

游戏运行只需要两个前置模组。下面的 Python 和 Lua 环境只供开发者离线测试、生成发布包时使用。已用 Python 3.11 与 lupa 2.9 的 Lua 5.4 运行。

在项目目录执行。可选的环境变量只指向可信的 DarnMenu 安装，兼容性测试会读入其两个原版脚本，在隔离目录内验证读写。不设变量时只运行十组自带测试。

```powershell
python -m pip install "lupa==2.9"
$env:MORECLEVERPALS_DARN_SCRIPTS = 'F:\SteamLibrary\steamapps\workshop\content\1623730\3769456391\Scripts'
python tools/test.py
python tools/build.py
```

构建会先跑测试，再核对版本、依赖、图标、文案署名和脚本清单。生成两份压缩包并回读校验。

| 路径 | 用途 |
| --- | --- |
| `dist/MoreCleverPals/` | 交给本地加载器或复制到官方上传器创建的目录。仅含 Info.json、thumbnail.png、Scripts。 |
| `dist/MoreCleverPals-0.0.5.zip` | 本地测试安装包，顶层为十位数字目录 `2004404690`，包名仍是 MoreCleverPals。 |
| `dist/MoreCleverPals-0.0.5-source.zip` | 开发快照，含文档、封面原图、测试与构建工具。 |
| `dist/MoreCleverPals.example.ini` | 从源码默认配置生成的示例。 |
| `dist/SHA256SUMS.txt` | 两份压缩包的校验值。 |

本地十位数字目录沿用 [Pocketpair 官方上传器本地创建逻辑](https://github.com/pocketpairjp/PalworldModUploader/blob/ebdf1dae73cc766a9dbdad2ea95c8fd36bb7cc17/PalworldModUploader/MainWindow.xaml.cs#L767-L789)。本项目仅生成一次本地随机值以便复用，发布时应使用 Steam 实际分配的 ID。需要给全新的本地目录放置测试包时，使用下方可选命令。它会检查前置和当前启用列表，拒绝覆盖不同内容的既有目录。不会启用模组或向 Steam 上传。

```powershell
python tools/build.py --stage 'F:\SteamLibrary\steamapps\workshop\content\1623730'
```

如更换 AI 生成的正方形原图，使用 `tools/Make-Thumbnail.ps1` 从 `art/MoreCleverPals.png` 生成 512×512 的包内预览图。常规构建使用已有 PNG。

已有测试包从旧版更新时运行 `python tools/build.py --update-local 'F:\SteamLibrary\steamapps\workshop\content\1623730'`。工具核对旧 ZIP 和本地文件，先备份到 `backups/`，再更新数字目录中的源文件。入口和版本清单最后替换，失败时尝试恢复。游戏会在下次启动部署新版。使用 `python -B tests/build_update_test.py -v` 可在临时目录验证更新和回滚。

## 更新已发布的工坊条目

[MoreCleverPals](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983) 已于 2026-12-26 公开。沿用 [Steam 发布记录](../workshop/SteamItem.json) 中的物品 ID `3863349983`。本地测试目录 `2004404690` 仅供开发。不要再次执行 `Create New Mod`，也不要同时加载本地版和订阅版。

1. 保留 `PackageName`，同步更新 Info.json、启动日志、工坊文案和开发日志的版本。根据[官方加载规则](https://github.com/pocketpairjp/PalworldModUploader/blob/main/PalworldModUploader/docs/en/04-Tech.md)，代码更新需递增版本。完成构建和[实机检查](acceptance.md)。
2. 获得更新授权后，使用 [Palworld Mod Uploader](https://github.com/pocketpairjp/PalworldModUploader/blob/main/PalworldModUploader/docs/en/03-ModUploader.md) 或其随附的 Steamworks 接口，核对现有条目的 ID、标题及所有权。上传目录使用 `dist/MoreCleverPals` 中的 Info.json、thumbnail.png 和 Scripts。保留上传器已有的本地元数据，勿上传开发快照、发布记录、前置模组、个人配置或存档。
3. 更新[中文](../workshop/zh-CN.txt)和 [English](../workshop/en.txt) 介绍、预览图及变更说明。核对必需物品 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) 和 [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391)。从 Steam 读回可见性、内容大小、前置和双语文案，确认访客页面可访问，再更新发布记录。
4. 使用 Steamworks 设置本地化文案时，选好语言后在同一次更新中同时提交 `SetItemTitle` 和 `SetItemDescription`。0.0.4 发布时仅设置简中介绍曾使简中标题为空，已补齐。检查两种语言的页面标题、正文、订阅按钮和[更新说明](https://steamcommunity.com/sharedfiles/filedetails/changelog/3863349983)。

## 卸载与配置

先在游戏里关闭总开关，回到世界等一两秒，让正在管理的临时设置交回游戏，再从模组管理停用并按提示重启。已有的食物消耗和正常搬运结果不会回滚。主配置在 `UE4SS\Mods\shared\MoreCleverPals.ini`。如果想保存偏好，保留这个文件即可。不要整份删除其他模组共用的 `DarnMenu_schema_index.lua` 和 `shared` 文件夹。
