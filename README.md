![Image-Obfuscator 图片混淆：左边是分块打乱的海岸，右边是还原后的灯塔](docs/images/cover.webp)

# 图片混淆 · Image-Obfuscator

把一组图片按你选的顺序打乱像素，连同操作步骤打成一个 ZIP。接收方在「阅读」里打开，翻到哪一页，就还原哪一页。也可以只处理一张图片，逐步对比、回退和重做。

Offline image scrambling, restoration and ZIP/CBZ reading for Android. Built with Flutter and Java.

**2.1.1** · Android 7.0+ · 中文界面 · 无需账号 · 发行版不申请联网权限

[使用指南](docs/usage.md) · [两页示例 ZIP](examples/quickstart.zip) · [更新记录](CHANGELOG.md) · [构建与测试](docs/build.md) · [源码导览](docs/architecture.md)

## 先试一次还原

1. **安装**：在仓库的 Releases 中选择一个 APK。大多数手机选 `arm64`，仅支持 32 位 ARM 的设备选 `armv7`。如果只有源码，见[自行构建](docs/build.md)。
2. **下载**：[quickstart.zip](examples/quickstart.zip)（约 473 KiB）。在文件页下载原文件，不要解压，也不要选整个工程的源码 ZIP。
3. **打开**：「阅读 → 打开 ZIP / CBZ」选择这个文件。先看到海边的灯塔，再看到湖上的帆船，就说明两页都已还原。包里的 `step.png` 不占页码。

> **混淆不等于保密。** 步骤图默认嵌入种子，另一台设备也能直接读取。若不希望随图提供种子，请关闭「嵌入种子」，而不只是关闭图面显示。敏感文件请使用专门的加密工具。[了解文件格式](docs/format.md)

## 从选图到阅读

<p align="center">
  <a href="docs/screens/single.webp"><img src="docs/screens/single.webp" width="23%" alt="处理：单张图片和多步编排"></a>
  <a href="docs/screens/tap-order.webp"><img src="docs/screens/tap-order.webp" width="23%" alt="选择与排序：按点选次序编号"></a>
  <a href="docs/screens/named-export.webp"><img src="docs/screens/named-export.webp" width="23%" alt="打包导出：文件名与种子选项"></a>
  <a href="docs/screens/comic.webp"><img src="docs/screens/comic.webp" width="23%" alt="阅读：按需还原的连续长卷"></a>
</p>

- **处理**：12 种算法，每步分别选择方向、轮数和种子。单张和多张共用一套编排。需要还原时尽量全程使用 PNG。
- **排序**：导入号不随拖动改变。想先看第 4、3、1 张？在「选择与排序 → 点选排序」依次点它们，确认后就是这三页。
- **导出**：单图、步骤 PNG 或自定义名称的 ZIP。可分别控制是否附步骤、是否嵌入种子、是否把种子画在图面上。
- **阅读**：支持连续长卷、左右单页、缩放、继续阅读和导出本页。阅读队列独立于处理队列。

[查看全部界面](docs/screens/README.md) · [独立步骤图样本](docs/example-steps.png) · [2.1.1 发行说明](docs/releases/v2.1.1.md) · [安装包校验与测试结果](docs/verification.md)

## 开发

界面在 [`lib/features/`](lib/features/)，会话状态在 [`lib/app/`](lib/app/)，图片处理与文件读写在 [Android 原生层](android/app/src/main/java/org/offline/pixelshuffle/)。没有 WebView 或配套服务器。

```bash
# 项目根目录；使用 Flutter 3.38.9 和 JDK 21
./tools/check.sh           # Dart 格式、静态分析、Flutter 测试、Java 像素回归
./tools/check.sh --android # 同上，另跑 Android 集成测试；需先配置 SDK
```

[构建 APK](docs/build.md) · [模块与数据流](docs/architecture.md) · [步骤图和接口](docs/format.md) · [贡献说明](CONTRIBUTING.md)

## 许可

[MIT](LICENSE) © 2026 RyanbinZ · design by RyanbinZ · [第三方许可](THIRD_PARTY.md)

开发过程使用了 AI 辅助。图片处理本身在设备上完成，不调用在线模型。
