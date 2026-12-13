# 许可与素材

项目代码和随附文档采用 [MIT License](LICENSE)，© 2026 RyanbinZ。第三方组件适用各自的许可，根目录的 MIT 声明不替代它们。

| 项目 | 用途与许可入口 |
| --- | --- |
| Flutter、Flutter 本地化及其依赖 | 界面与运行时。[Flutter 许可原文](docs/licenses/Flutter-LICENSE.txt)；构建所含的组件许可可在应用内「关于 → 开源许可」查看。 |
| AndroidX、Gradle Wrapper | Android 集成与构建。[Apache License 2.0](docs/licenses/Apache-2.0.txt)。保留 Wrapper 脚本中的原始版权头。 |
| JUnit 4、Robolectric | 只用于 Android 测试，版本见 [common.gradle](android/app/common.gradle)。不作为运行时代码放入应用。 |

Flutter 依赖列表见 [pubspec.yaml](pubspec.yaml)，当前解析版本见 [pubspec.lock](pubspec.lock)。构建工具会生成 `assets/flutter_assets/NOTICES.Z`。应用读取其中的完整原文；分段只改变显示方式，不改动复制内容。调整依赖或重新分发前请复核对应版本的许可与署名。

## 图标与插画

- design by RyanbinZ。白底图标由项目提供的黑色线稿处理而来：[PNG](docs/branding/icon.png) · [ICO](docs/branding/icon.ico) · [启动器示意](docs/branding/launcher-white.png)。可选的 [launcher.py](tools/launcher.py) 以外部 RGBA 线稿为输入；编译不需要原始上传文件。
- [湖畔](assets/lake.webp)与[海岬](assets/cape.webp)是应用内置的示例插画。[首页封面](docs/images/cover.webp)与[社交分享预览图](docs/branding/social-preview.png)中的乱序区域由项目的分块算法生成。两页示例 ZIP 也由这两张插画缩放后制作，不含用户照片。
- [界面图](docs/screens/README.md)来自 Flutter 组件测试。用于截图的外部中文字体文件不随仓库或应用分发。文档、测试、示例 ZIP 都不作为 Flutter 运行时资源打包。
