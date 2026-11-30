# 盖 · 桌面猫

盖是一只银黑虎斑长毛猫。它会在桌面上巡视、洗脸、蜷起来睡觉。日常模式下，单击可以摸头，双击会丢出毛线球。玩纸箱捉迷藏时，留意箱口偶尔冒出的耳尖。

<img src="assets/sit.png" alt="盖坐着看你" height="155">　<img src="assets/pounce.png" alt="盖向前扑" height="118">　<img src="assets/sleep.png" alt="盖蜷起来睡觉" height="85">

## 1.1.0 下载与使用

| 系统 | 已发布版本下载 | 启动 |
| --- | --- | --- |
| Windows 10 / 11（.NET Framework 4.8） | [Windows 便携包](https://github.com/Thri1ly/gaizi/releases/latest/download/Gaizi-Windows.zip) | 解压后双击 **盖.exe**。右键猫咪打开设置。 |
| macOS 11 或更新，Apple 芯片与 Intel | [Mac 通用版](https://github.com/Thri1ly/gaizi/releases/latest/download/Gaizi-macOS.zip) | 在 Finder 解压，将 **盖.app** 拖进「应用程序」。菜单栏猫脸可打开设置或召回盖。 |

上表链接指向 GitHub 最新公开发行版。驾驶模式从 1.1.0 开始提供。此版本的两份 **使用手册.html** 各有 38 项离线 SVG 动画，支持暂停和重播。[Windows 图鉴](manual/使用手册.html) · [Mac 图鉴](mac/manual/使用手册.html)

## 驾驶模式

打开「猫咪小屋 · 设置」，在「生活设置」打开「驾驶模式」。预览中可以看到盖坐进驾驶座，点「保存设置」后，桌面造型和「陪伴手帐」的互动按钮会一起切换。

<img src="assets/drive.png" alt="坐在驾驶座上的银黑虎斑猫盖" width="240">

| 玩法 | 操作与反馈 |
| --- | --- |
| 闪灯招呼 | 单击车身，或从菜单选择「闪灯招呼」，盖会闪两次前灯。 |
| 环屏兜风 | 双击车身或选「环屏兜风」。车先接入所在显示器最近的工作区边缘，沿四边绕完一圈，回到接入点停车。 |
| 倒车入位 | 选「倒车入位」，观察车位标记。车辆先向前挪出距离，再向后倒入车位。 |
| 停车休息 | 行驶中选「停车休息」可原地停下。拖动、隐藏、召回或关闭驾驶模式也会结束行驶。 |

每次启动兜风或倒车，手帐的游戏次数加一。闪灯和停车不计数。关闭「驾驶模式」并保存，即可继续摸头、喂鱼、丢毛线球。

## 产品需求与调研依据

| 需求 | 在成品中的实现 | 调研依据 |
| --- | --- | --- |
| 宠物一眼可认 | 以用户提供的照片为原型绘制九幅透明姿态。保留眉心 M 纹、黑色耳尖、浅绿金瞳、长白胸毛与蓬松深色尾巴。坐、走、扑、吃、睡、洗脸、被摸和被抱有对应姿态，走路另有换步帧。 | 用户照片 |
| 不操作时也会生活 | 在本显示器工作区巡视、停下洗脸、打盹。游戏时追光标，追上后可停下来观察。 | [oneko.js 的动作和追逐逻辑](https://github.com/adryd325/oneko.js/blob/main/oneko.js) |
| 互动立刻可见 | 单击摸头、拖动抱起、喂鱼、双击丢球。游戏次数、最近喂食时间及抚摸次数写入手帐。 | [VPet 的互动、喂食和动作设计](https://github.com/LorisYounger/VPet) |
| 可以真正一起玩 | 纸箱捉迷藏随机选箱，让耳尖充当线索。猜错时纸团弹出，猜中时猫现身冒心。毛线球有独立运动轨迹，猫会追到并扑住。 | 纸箱机制为本项目原创。球的回弹实际使用 [tween.js v25.0.0 的 Bounce.Out](https://github.com/tweenjs/tween.js/blob/v25.0.0/src/Easing.ts) 的 C# 移植 |
| 可以开车游桌面 | 驾驶造型使用同一只猫的透明车辆插画。可预览、招呼、绕屏一圈、倒车及中途停车。 | 用户提供的角色与驾驶玩法需求 |
| 桌面保持可用 | 透明边缘允许点到后面的应用，通知区域提供隐藏、穿透、召回和退出。启动第二份程序时召回已有实例。 | [Shijima-Qt 的桌面角色与透明区交互](https://github.com/pixelomer/Shijima-Qt/blob/main/com.pixelomer.ShijimaQt.metainfo.xml) |
| 调整陪伴节奏 | 原生配置窗口可切换驾驶或日常，调整昵称、大小及陪伴节奏，手帐提供当前模式的快捷操作。专注到点后，Windows 可显示气泡和系统提醒，Mac 通过气泡及菜单栏反馈。 | 根据桌面工作场景设计 |
| 可以离线学会 | 两份 HTML 手册各内嵌 38 项 SVG 动画，含 33 项日常与桌面操作、5 项驾驶操作。角色与车辆均使用实机素材。 | 用户需求 |

## Windows 构建与验证

Windows 10/11，.NET Framework 4.8，Windows PowerShell。源码包已含全部成品素材和手册。进入包含本文件的目录，在 PowerShell 运行以下命令。

```powershell
.\build.ps1
```

构建脚本调用 Windows 的 C# 编译器，生成 AnyCPU 桌面程序，并将手册及开源许可复制到 `release`。PNG、三段原创合成音效、图标、手册和许可同时嵌入 EXE。单独移动 EXE 后也可从菜单打开手册。

运行以下命令可以检查刚构建的版本。测试在独立的 Windows 桌面创建临时存档，在两个进程间检查保存与恢复，并等待一次完整的一分钟专注。

```powershell
.\tests\run.ps1
```

| 文件 | 职责 |
| --- | --- |
| `src/Program.cs`、`src/DesktopApp.cs` | 单实例、托盘和菜单、专注计时、保存和召回 |
| `src/PetWindow.cs`、`src/PetMotion.cs`、`src/BoxDrawing.cs` | 动作状态、手势、屏幕边界、纸箱命中、逐帧绘制 |
| `src/SettingsWindow.cs` | 生活设置、预览、陪伴手帐 |
| `src/State.cs` | 默认值、输入边界、本地 XML 存储与备份恢复 |
| `src/Assets.cs` | 角色资源缓存、音效和回弹曲线 |
| `assets`、`manual`、`licenses` | 运行所需资源及上游 MIT 许可 |

## Mac 构建与验证

Mac 源码位于 `mac/src`，通过 AppKit 实现桌宠与设置窗口。在 Mac 上运行 `bash mac/build.sh` 即可构建通用应用。[构建与验证说明](mac/README.md)

## 存档

Windows 将存档保存在 `%LOCALAPPDATA%\Mistpaw`，macOS 使用 `~/Library/Application Support/Mistpaw`。更名后继续读取原有互动记录，已设置的个性昵称也会保留。

在 Windows 上，每次确认设置、完成专注或发生计数互动后，软件会写入 `%LOCALAPPDATA%\Mistpaw\state.xml`。文件以临时文件替换，上一版保存在 `state.xml.bak`。从备份恢复时先退出软件。隐藏、穿透、当前位置和正在进行的游戏仅在本次运行中有效。

## 素材和开源许可

使用内置 ImageGen，先根据照片生成九宫格透明姿态，再根据同一角色补绘一张收爪换步图。角色、场景和道具的原型与运动用途如下。

- 角色图提示词要点：同一只成年银黑长毛虎斑，金绿色眼睛、耳簇、额头 M 纹、奶白胸毛、浓密大尾巴；自然史手绘插画，清楚的轮廓，透明背景；分别呈现正面坐姿、朝右行走、换步、朝右扑、蜷睡、舔爪、俯身吃鱼、闭眼仰头、被抱起。
- 换步图提示词要点：保持角色和画风一致，朝右行进，近侧前爪屈起，另一只前爪垂直承重，后脚向腹部收拢，完整侧身轮廓。
- 九张日常姿态与驾驶图 `assets/drive.png` 均位于 `assets`。桌面和手册共享角色形象。三只纸箱、毛线球、鱼碗、爱心及手册示意界面均由项目代码绘制。
- `Easing.BounceOut` 源自 tween.js v25.0.0。完整 MIT 许可及 Robert Penner 署名随软件和源码提供。[上游许可](https://github.com/tweenjs/tween.js/blob/v25.0.0/LICENSE)
