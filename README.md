![Image-Obfuscator：混淆后的海岸图片与还原后的灯塔](docs/images/cover.webp)

# 图片混淆 · Image-Obfuscator

面向 Android 的离线图片混淆与还原工具，支持多步操作、批量排序、步骤图和 ZIP / CBZ 阅读。使用 Flutter 构建界面，Android 原生层处理像素与压缩包；发行版无需账号，也不申请联网权限。

**2.1.1** · Android 7.0+ · 中文界面 · MIT

[使用指南](docs/usage.md) · [源码导览](docs/architecture.md) · [构建与测试](docs/build.md) · [文件格式](docs/format.md) · [更新记录](CHANGELOG.md)

> **安全提示：** 图片混淆不是加密。步骤图可能包含还原所需的种子，不适用于保护敏感文件；请使用专门的加密工具。

## 实现思路

- **分层处理：** Flutter 负责界面、用户操作和会话；通过 `org.offline.pixelshuffle/studio2` MethodChannel 请求 Android 原生层完成解码、像素变换、ZIP 读写和导出。全尺寸像素与文件流不经 Flutter 通道传递。
- **用计划描述可逆操作：** `Op` 表示单步算法或格式切换，`Plan` 负责组合、重排、切片和生成逆向操作。缺失种子以 `null` 表示，空字符串仍是有效值。
- **身份与顺序分离：** 队列条目使用稳定 ID；导入序号、屏幕位置和最终输出页码分别处理，排序与跳过失败项不会混淆条目身份。
- **异步任务可取消：** `Studio` 集中管理平台调用和会话状态，以 ticket 忽略或取消过期任务；大图和压缩包由原生端按需读取、处理。

## 代码结构

| 路径 | 职责 |
| --- | --- |
| `lib/main.dart`、`lib/ui/` | 应用入口、主题、通用控件与布局 |
| `lib/app/` | Flutter 会话状态、导航及平台桥接 |
| `lib/core/` | 操作计划、队列模型与许可数据 |
| `lib/features/` | 编辑、历史、导出、阅读、排序、试错和关于页面 |
| `android/app/src/main/java/org/offline/pixelshuffle/` | 文件选择、像素引擎、步骤记录、工作队列及 ZIP 处理 |
| `test/`、`android/app/src/test/` | Dart 组件与模型测试、Java 像素回归和 Android 集成测试 |

更详细的模块关系和数据流见[源码导览](docs/architecture.md)；算法步骤与步骤图格式见[文件格式说明](docs/format.md)。

## 开发与验证

验证环境为 Flutter 3.38.9、Dart 3.10.8、JDK 21。配置好 Flutter 与 Android 工具链后，在项目根目录运行：

```bash
bash tools/check.sh
```

此命令运行 Dart 格式检查、静态分析、Flutter 测试及 Java 像素回归。配置 `FLUTTER_ROOT` 和 `ANDROID_HOME` 后，可运行 `bash tools/check.sh --android` 增加 Android 集成测试。完整环境说明见[构建文档](docs/build.md)。

## 许可

项目采用 [MIT 许可证](LICENSE)。依赖项许可见 [第三方许可说明](THIRD_PARTY.md)。
