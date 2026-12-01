# IconSwitcher：给桌面快捷方式换图标

一个 PowerShell 脚本，把桌面 `.lnk` / `.url` 的图标换成指定 `.ico`，或从图标池里随机挑一个；每次替换前自动备份，可按历史一键回退。

## 功能

- **随机替换**：从图标池随机给一个桌面快捷方式换图标；`-IncludeUrl` 时连 `.url` 一起处理。
- **定向替换**：`-ShortcutName` 指定快捷方式，`-IconPath` 指定图标文件。
- **预览**：`-DryRun` 只打印会换成什么，不动任何文件。
- **备份与回退**：替换前把原快捷方式复制进 `IconBackup\`，历史追加进 `IconSwitcher.config.json`；`-Restore` 按历史倒序全部退回，`-Status` 查看历史。
- **图标池生成**：`-BuildIcons` 把图片批量转成 `.ico`，每个含 16/32/48/64/128/256 六种尺寸、等比缩放居中；`-Count` 控制数量，`0` 表示剩余全部。
- **菜单模式**：双击 `IconSwitcher.cmd` 进菜单——1 随机替换、2 回退全部、3 查看状态、4 只看预览、5 从图片生成图标池、0 退出；每次动作结束回到菜单，不会自动关窗。

## 用法

```powershell
.\IconSwitcher.ps1 -Apply -DryRun                     # 只看随机结果
.\IconSwitcher.ps1 -Apply                             # 随机换一个
.\IconSwitcher.ps1 -Apply -ShortcutName 'FastCopy'    # 指定快捷方式
.\IconSwitcher.ps1 -Apply -IconPath 'D:\icons\x.ico' # 指定图标
.\IconSwitcher.ps1 -Apply -IncludeUrl                 # 连 .url 一起换
.\IconSwitcher.ps1 -Status                            # 查看替换历史
.\IconSwitcher.ps1 -Restore                           # 按历史倒序回退
.\IconSwitcher.ps1 -BuildIcons -Count 20 -ImageDir 'D:\pics'
```

## 环境与安装

Windows + PowerShell 5.1 及以上。依赖系统自带的 Shell COM（WScript.Shell）与 `System.Drawing`，无第三方包、不联网。解压后即可使用，不需要安装。

## 配置

- `-ImageDir`：生成图标池时的图片目录，**必须显式给出**（脚本不再内置默认路径）。
- `Icons\`：图标池；`IconBackup\`：替换前的快捷方式备份；`IconSwitcher.config.json`：替换历史（自动维护，不要手改）。
- 这三个都是运行时生成，已在 `.gitignore` 中排除。
- 脚本含中文字面量，请保持 **UTF-8 with BOM**。

## 已知问题

- 只改 `.lnk` / `.url` 的图标，不改 `.exe` 自身图标，也不改文件关联。
- 桌面图标缓存可能延迟，个别情况需要重启 explorer 或注销后才看到新图标。
- 不处理开始菜单与任务栏固定项。
- 快捷方式里存的是 `.ico` 的绝对路径，移动或删除 `Icons\` 目录后旧图标会失效，用 `-Restore` 退回原图标。
- 只支持 Windows。
