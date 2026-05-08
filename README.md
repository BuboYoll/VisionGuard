# VisionGuard

**中文** | [English](README.en.md)

一款 macOS 护眼 app，帮助长时间使用屏幕的人保护视力。

## 功能

- **定时休息提醒**：按设定间隔提醒远眺，缓解睫状肌疲劳。
- **眨眼提醒**：通过摄像头检测眨眼频率，频率过低时通过屏幕四周渐变变色提醒眨眼，缓解干眼症。基于 [BlinkMore](https://github.com/oxremy/BlinkMore) 改进，支持选择外接摄像头（如 Continuity Camera 接入的 iPhone）。
- **动态色温**：类 f.lux 的色温自动调节，减少蓝光对睡眠的影响。

## 系统要求

- macOS 14.0 或更高版本
- Apple Silicon (M1/M2/M3/M4)

## 安装

1. 前往 [Releases](../../releases) 下载最新的 `VisionGuard-x.y.dmg`
2. 双击 DMG，把 `VisionGuard.app` 拖到 `Applications` 文件夹
3. **首次打开**：在 `应用程序` 中**右键** VisionGuard → **打开** → 弹窗中再次点 **打开**

> ⚠️ 当前版本未经 Apple 公证（notarization），所以首次打开需要绕过 Gatekeeper。这是正常的。
>
> 如果提示 "VisionGuard 已损坏，无法打开"，在终端运行下面这条命令去除隔离属性即可：
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/VisionGuard.app
> ```

## 权限说明

首次启动时，系统会请求**摄像头权限**——这是眨眼检测功能必需的，所有图像处理都在本地完成，不会上传任何数据。

## 从源码构建

```bash
git clone <this-repo-url>
cd VisionGuard
open VisionGuard.xcodeproj
```

在 Xcode 中：Scheme → Edit Scheme → Run 配置改为 **Release** → Product → Archive → Distribute App → Custom → Copy App。

## License

[Apache License 2.0](LICENSE)
