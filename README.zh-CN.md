# PMX Viewer：Mac 和 Windows 上最好用的 MMD 模型查看器

[English](README.md) · **简体中文** · [日本語](README.ja.md) · [한국어](README.ko.md)

[![Release](https://img.shields.io/github/v/release/AniPlotStudio/PMX-Viewer)](../../releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple)
![Windows 10+](https://img.shields.io/badge/Windows-10%2B-0078D4?logo=windows)
![Apple silicon + Intel + x64 + ARM64](https://img.shields.io/badge/arch-Apple%20silicon%20%7C%20Intel%20%7C%20x64%20%7C%20ARM64-555555)
[![License: PolyForm Noncommercial](https://img.shields.io/badge/license-PolyForm%20Noncommercial-blue)](LICENSE.md)
![Languages](https://img.shields.io/badge/UI-EN%20%7C%20%E4%B8%AD%E6%96%87%20%7C%20%E6%97%A5%E6%9C%AC%E8%AA%9E%20%7C%20%ED%95%9C%EA%B5%AD%EC%96%B4-orange)

**PMX Viewer 是一款免费的 Mac 和 Windows 原生应用，用来打开和预览 MikuMikuDance（MMD）模型文件（`.pmx`）。** 在访达里选中模型按空格就能 3D 查看，文件图标直接显示模型缩略图，也能用轻巧的查看器打开。Windows 上则在资源管理器的预览窗格里 3D 查看。不用装 MikuMikuDance、虚拟机或 Blender。

一行命令安装（粘贴到“终端”）：

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

Windows 上粘贴到 PowerShell：

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

![PMX Viewer 演示：换角度、放大、切换显示模式、地面网格和深色背景](docs/demo.gif)

<sub>模型：YYB 式初音未来 NT（作者 SANMU YYB）· 初音未来 © Crypton Future Media, INC. www.piapro.net</sub>

## 为什么用 PMX Viewer

- **在访达和 Windows 资源管理器里即时 3D 预览。** Mac 上按空格快速查看，Windows 上打开预览窗格（`Alt+P`），不用启动大软件就能旋转、缩放、平移。
- **一眼找到想要的模型。** 访达和 Windows 资源管理器的缩略图都直接显示模型全身，下载的一堆模型不再是一模一样的白图标。
- **还原作者做的样子。** 材质使用模型自带的 toon 和 sphere 贴图，按 MMD 的方式着色。
- **适合检查模型。** 六种显示模式（含线框和法线）、单独显示某个材质、列出缺失的贴图。
- **原生、私密、安全。** Mac 版用 Swift 编写（经 Apple 签名和公证），Windows 版用 Rust 编写（支持 x64 和 ARM64）。完全离线、不收集任何数据。
- **两个系统看起来一样。** Windows 版用和 Mac 版相同的 toon 着色、取景和六种显示模式。
- **免费开源**，非商业用途随便用。

## 目录

- [为什么用 PMX Viewer](#为什么用-pmx-viewer)
- [功能](#功能)
- [系统要求](#系统要求)
- [安装（Mac）](#安装mac)
- [Windows](#windows)
- [使用（Mac）](#使用mac)
- [设置（Mac）](#设置mac)
- [常见问题](#常见问题)
- [故障排除](#故障排除)
- [卸载](#卸载)
- [隐私与权限](#隐私与权限)
- [协议](#协议)

## 功能

| | |
|---|---|
| **即时预览** | **Mac：** 访达里选中 `.pmx` 按空格（快速查看）。**Windows：** 在资源管理器预览窗格（`Alt+P`）里直接旋转、缩放、平移。 |
| **缩略图** | 访达和 Windows 资源管理器里，`.pmx` 图标都直接显示模型全身 3D 渲染图。 |
| **查看器** | Mac 和 Windows 上双击 `.pmx` 都在轻巧的独立窗口里打开。 |
| **显示模式** | 两端一致的六种模式：贴图、无光平涂、白模、贴图 + 线框、线框、法线配色。 |
| **检查** | 两端都支持深浅背景；Mac 版另带地面网格、单个材质显隐或独显、缺失贴图列表。 |
| **导出画面** | Mac 版支持把当前画面拷贝到剪贴板，可选透明背景。 |
| **界面语言** | Mac 版支持英文、简体中文、日文、韩文（跟随系统语言）；Windows 版界面目前为英文。 |

![显示模式](docs/display-modes.png)

PMX Viewer 显示 PMX 2.0 和 2.1 文件的网格、材质和贴图。材质按 MMD 的方式使用 toon 和 sphere 贴图着色。不播放动作，也不计算骨骼、表情和物理。

## 系统要求

- macOS 13 Ventura 或更新版本
- Apple 芯片或 Intel 芯片的 Mac
- Windows 10 或更新版本（x64 或 ARM64），见 [Windows](#windows)

## 安装（Mac）

### 一行命令安装

粘贴到“终端”：

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

脚本会下载最新的已公证版本、校验 SHA-256、把 PMX Viewer 复制到“应用程序”，并开启快速查看扩展。以后再跑一次就是更新。

### 手动安装（DMG）

1. 在 [Releases](../../releases) 页面下载 `PMX-Viewer-<版本>.dmg`。
2. 打开 DMG，把 **PMX Viewer** 拖进 **应用程序** 文件夹。
3. 在“应用程序”里打开一次 **PMX Viewer**。系统会提示这是从互联网下载的 App，点 **打开**。第一次打开时，系统会登记空格预览和缩略图两个扩展。
4. 在访达里选中任意 `.pmx` 文件，按空格。

本程序使用 Developer ID 签名，并通过了苹果公证。

确认扩展已启用：macOS 15 及以后打开 **系统设置 → 通用 → 登录项与扩展 → 快速查看**，macOS 13–14 打开 **系统设置 → 隐私与安全性 → 扩展 → 快速查看**，确认 **PMX Viewer** 已打开。

## Windows

### 能做什么

| | |
|---|---|
| **缩略图** | 资源管理器里，`.pmx` 文件在中图标、大图标、超大图标视图下显示模型全身。 |
| **预览窗格** | 打开预览窗格（**查看 → 显示 → 预览窗格**，或 Alt+P），选中 `.pmx` 文件。拖动旋转，右键拖动平移，滚轮缩放。 |
| **查看器** | 双击 `.pmx` 文件用 PMX Viewer 打开。**视图**菜单或按键 `1`–`6` 切换六种显示模式，`B` 切换深色背景，`F` 或双击复位。把文件拖进窗口即可打开。 |

### 安装

粘贴到 PowerShell（不需要管理员权限）：

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

脚本会自动选 x64 或 ARM64 版本、校验 SHA-256、装进你的用户目录，并为 `.pmx` 注册缩略图、预览窗格和查看器。如果已有别的软件打开 `.pmx`，它仍是默认程序，可用 **打开方式 → PMX Viewer**。随时重跑这行命令即可更新。

### 卸载

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
```

### 手动安装（ZIP）

1. 从 [Releases](../../releases/latest) 页面下载 `PMX-Viewer-<version>-windows-x64.zip`（Intel/AMD 电脑）或 `PMX-Viewer-<version>-windows-arm64.zip`（ARM 电脑）。
2. 在 PowerShell 用下载好的 ZIP 运行安装脚本（无需先解压）：

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -From "<ZIP 路径>"
```

如果只想试一下独立查看器、不注册资源管理器缩略图和预览窗格，直接解压后运行 `PMXViewer.exe` 即可。

### 说明

- 用 PowerShell 一行命令安装不需要管理员权限。
- 放在网络共享上的模型，缩略图不带贴图：Windows 交给缩略图程序时不告诉它文件在哪。把模型文件夹复制到本机磁盘就有贴图了。
- 缩略图还是旧图标时，注销重新登录，或重启资源管理器。

## 使用（Mac）

### 空格预览

在访达里选中 `.pmx` 文件按 **空格**，用下面的鼠标、触控板或键盘操作查看，再按一次空格关闭。

### 查看器

双击 `.pmx` 文件，或者把文件拖到 PMX Viewer 图标上。如果双击时打开的是别的程序，右键文件选 **打开方式 → PMX Viewer**。

### 鼠标和触控板

| 动作 | 鼠标 | 触控板 |
|---|---|---|
| 旋转 | 拖动 | 按住拖动 |
| 朝光标处缩放 | 滚轮，或按住 ⌥ 上下拖动 | 双指上下滑，或捏合 |
| 平移 | 右键拖动、中键拖动或按住 ⇧ 拖动 | 按住 ⇧ 双指滑动 |
| 重置视角 | 双击 | 双击 |

### 键盘

先在模型上点一下，让画面接收键盘。

| 按键 | 作用 |
|---|---|
| `1` `2` `3` `4` `7` | 正面、背面、右侧、左侧、俯视 |
| 方向键 | 旋转 |
| `+` / `-` | 放大 / 缩小 |
| `F` | 重置视角 |
| `R` | 开关自动旋转 |
| `W` | 切换到下一种显示模式 |
| `G` | 开关地面网格 |
| `B` | 切换深浅背景 |

### 工具条

![工具条](docs/toolbar.png)

鼠标停在按钮上会显示名称。从左到右：

| 按钮 | 作用 |
|---|---|
| 视角 | 重置视角，或切到正面、背面、右侧、左侧、俯视 |
| 自动旋转 | 让模型像转台一样慢慢转 |
| 显示模式 | 贴图、无光平涂、白模、贴图 + 线框、线框、法线配色 |
| 地面网格 | 模型脚下渐隐的网格和一片柔和的影子 |
| 背景 | 在浅色和深色背景之间切换 |
| 材质列表 | 勾选显示或隐藏；点 **仅此** 只显示这一个；**全部显示** / **全部隐藏** |
| 拷贝画面 | 把当前画面拷贝到剪贴板；按住 ⌥ 点按拷贝透明背景 |
| 设置 | 见 [设置（Mac）](#设置mac) |
| 操作说明 | 鼠标、触控板和键盘操作的速查 |

找不到某张贴图时，左上角会出现橙色标签，点它可以看到缺了哪些文件。

## 设置（Mac）

点齿轮按钮。设置在空格预览和查看器之间共用。

| 设置项 | 效果 |
|---|---|
| 鼠标滚轮向前推为缩小 | 反转滚轮缩放方向 |
| 触控板双指滑动改为平移 | 双指滑动改成平移（捏合仍然缩放） |
| 反转拖动旋转方向 | 拖动时模型往反方向转 |
| 每次打开时使用深色背景 | 每个模型都以深色背景打开 |
| 每次打开时显示地面网格 | 每个模型打开时都显示地面网格 |

## 常见问题

**Mac 上怎么打开 PMX 文件？**
装好 PMX Viewer 后，在访达里选中 `.pmx` 文件按空格，或双击用查看器打开。

**Windows 资源管理器怎么显示 PMX 缩略图和 3D 预览？**
用上面的一行 PowerShell 命令安装 Windows 版。装好后 `.pmx` 文件图标直接显示模型渲染图，打开预览窗格（`Alt+P`）就能 3D 查看，双击用查看器打开。

**Windows 的 x64 和 ARM64 两个包怎么选？**
常见的 Intel、AMD 电脑选 `x64`；骁龙等 ARM 芯片 Windows 笔记本（以及 Apple 芯片 Mac 上的 Windows 虚拟机）选 `arm64`。用一行安装命令会自动识别，不用自己挑。

**Windows 安装需要管理员权限吗？**
不需要。脚本只装在当前用户目录 `%LOCALAPPDATA%\Programs\PMX Viewer`，并只写当前用户的 `HKCU` 注册表项。

**macOS 上有 MikuMikuDance 查看器吗？**
MikuMikuDance 本身只能在 Windows 上运行。PMX Viewer 是支持 Mac 和 Windows 的原生应用，不用 MikuMikuDance 就能查看 MMD 模型（PMX 2.0 和 2.1）。

**访达能显示 PMX 文件的缩略图吗？**
能。安装后每个 `.pmx` 文件的图标都是模型渲染图。

**能播放 VMD 动作或物理吗？**
不能。PMX Viewer 用来看模型；做动画请用 MikuMikuDance，或 Blender 加 MMD Tools 插件。

**能打开 PMD 文件吗？**
暂时不能，只支持 `.pmx`。

**免费吗？**
非商业用途免费；协议不允许商业使用。

## 故障排除

**按空格只看到文件图标，没有模型。**
先从“应用程序”里打开一次 PMX Viewer，再在终端运行 `qlmanage -r`。确认快速查看扩展里 PMX Viewer 已打开（见 [安装（Mac）](#安装mac)）。如果装过别的 PMX 快速查看插件，请删掉，系统同一时间只用一个。

**模型是白的，或者有些部分没有贴图。**
贴图按模型里记录的路径、相对 `.pmx` 文件所在位置读取。点左上角的橙色标签看缺了哪些文件，把模型的贴图文件夹放在它旁边。暂不支持 DDS 贴图。

**缩略图还是旧的图标。**
- **Mac：** 在终端运行 `qlmanage -r cache`，再重新打开访达窗口。
- **Windows：** 注销重新登录，或重启资源管理器。如果模型放在网络共享盘上，请复制到本机磁盘以加载贴图。

**模型很小、很大或者不在中间。**
双击画面或按 `F` 重置。有的模型带着离身体很远的零散顶点，取景会把它们也框进去，用缩放和平移靠近即可。

**第一次打开提示“无法打开 PMX Viewer”。**
请确认 DMG 是从本仓库的 Releases 页面下载的。

## 卸载

### Mac

1. 退出 PMX Viewer，把它从“应用程序”拖到废纸篓。
2. 可选：删除设置文件夹 `~/Library/Group Containers/<TeamID>.com.aniplot.pmxviewer`。
3. 在终端运行 `qlmanage -r`。

### Windows

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
```

命令会删掉 `%LOCALAPPDATA%\Programs\PMX Viewer`、开始菜单快捷方式以及安装时写入的注册表项。

## 隐私与权限

PMX Viewer 在 Mac 和 Windows 上都完全离线运行，不收集任何数据。

- **Mac：** 快速查看扩展运行在沙盒里，而模型的贴图通常放在旁边的文件夹中，所以扩展申请了只读整个磁盘的权限。它只读取你正在预览的 `.pmx` 文件和它引用的贴图（最多往上两级文件夹），除了自己的设置文件不写任何东西。也因为这个权限，PMX Viewer 在这里发布，而不上 Mac App Store。
- **Windows：** 安装脚本只把文件放进当前用户目录（`%LOCALAPPDATA%\Programs\PMX Viewer`），只在当前用户注册表（`HKCU`）里登记 `.pmx` 扩展，不需要管理员权限，也没有常驻后台服务。程序只读取你选中的 `.pmx` 文件和它旁边的贴图（最多往上两级文件夹）。

## 协议

PMX Viewer 以 [PolyForm Noncommercial License 1.0.0](LICENSE.md) 发布。个人、爱好、研究、教育，以及慈善和公共机构等非商业用途，都可以免费使用、修改和分享；不允许商业用途。协议以英文原文为准。

用 PMX Viewer 打开的模型仍遵守各自的使用条款。
