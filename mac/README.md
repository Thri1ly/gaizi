# 盖 · macOS

macOS 11 Big Sur 或更新版本。发行包中的同一个「盖.app」包含 Apple 芯片与 Intel 两种机器码。程序使用系统自带的 AppKit，图片、音效、菜单和手册均在本地。

## 在 Mac 安装

1. 用 Finder 双击解压「盖桌宠-macOS.zip」，将「盖.app」拖到「应用程序」。
2. 双击打开。猫从主显示器右下角出现，屏幕顶部的菜单栏会出现猫脸。
3. 单击猫咪摸头，双击丢毛线球。双指辅助点按猫咪，或按住 Control 单击，打开「猫咪小屋 · 设置」。菜单栏猫脸也可以打开设置或召回猫咪。

发行版使用本地代码签名，未使用 Apple Developer ID 公证。首次打开若出现无法验证开发者的提示，可在确认来源后，在「系统设置 → 隐私与安全性」里为盖选择「仍要打开」。较旧系统的入口在「系统偏好设置 → 安全性与隐私 → 通用」。[Apple 官方说明](https://support.apple.com/zh-cn/102445)

## 数据与运行方式

设置与手帐存放在 `~/Library/Application Support/Mistpaw/state.json`，上一个有效版本保存为 `state.json.bak`。AppKit 使用系统屏幕坐标处理多显示器和 Retina 缩放。设定的猫咪大小以逻辑点计算。可通过菜单开启穿透、隐藏、召回及退出。正在计时的专注会在菜单栏显示剩余时间，完成后显示勾号。

升级到 1.0.1 后，旧存档中的默认昵称「雾爪」会显示为「盖」，自定义昵称、设置和陪伴记录都会保留。之后仍可在「猫咪小屋」改名。

**使用手册.html** 用可暂停、重播的 SVG 动画演示各项功能。可以从应用菜单打开，也可以在解压目录直接双击阅读。

## 在 Mac 从源码构建和验证

打开终端，进入本文件所在的 `mac` 目录。构建需要 Xcode Command Line Tools 和支持 arm64 的 macOS SDK。资源目录 `../assets` 和 `../licenses` 已随源码包提供。

```bash
bash build.sh
codesign --verify --all-architectures --strict --verbose=2 "dist/盖.app"
lipo -archs "dist/盖.app/Contents/MacOS/Mistpaw"
"dist/盖.app/Contents/MacOS/Mistpaw" --self-test
```

自测需要已登录的 Mac 图形会话，会短暂显示测试窗口，使用独立临时目录验证素材、设置控件、存档、透明面板、纸箱命中与毛线球运动。可将已有发行包的应用路径代入最后三条命令。

自测还会读取旧版存档，检查默认名升级、自定义昵称、投喂时间和累计记录，并验证主动改回旧昵称后的保存与重启。

在装有 Python 3 的任意系统上，可运行 `python3 tests/check_release.py /路径/盖桌宠-macOS.zip` 复查本次发行包。

猫的九张姿态与 Windows 版共用。毛线球回弹曲线移植自 tween.js v25.0.0，MIT 许可随应用提供。[上游实现](https://github.com/tweenjs/tween.js/blob/v25.0.0/src/Easing.ts)
