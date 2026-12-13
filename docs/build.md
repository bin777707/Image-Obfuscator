# 构建与测试

[首页](../README.md) · [源码导览](architecture.md) · [验证记录](verification.md)

本工程是 Flutter Android 应用。只做像素回归时装 JDK 即可；开发界面需要 Flutter；运行原生测试和打包还需要 Android SDK。构建首次下载依赖需要网络，应用发行版的图片处理不依赖网络。

## 1. 准备环境

| 工具 | 验证版本或要求 |
| --- | --- |
| Flutter / Dart | Flutter 3.38.9 stable，配套 Dart 3.10.8。保留 `pubspec.lock`。 |
| Java | JDK 21（含 `javac`），源码级别 17。 |
| Android | Platform 36，Build Tools 36.0.0，Platform Tools；最低运行版本 API 24。 |
| Gradle / AGP | 仓库内的 Gradle Wrapper 9.3.1，Android Gradle Plugin 9.1.0。 |
| 常规 Flutter 构建 | Flutter 3.38.9 指定 NDK `28.2.13676358`，用 SDK Manager 安装。 |
| 分阶段构建 | Bash、`unzip`、`llvm-strip`（验证用 LLVM 19，也可用 NDK 内的版本）。不要求安装完整 NDK。 |

下面以 Linux / macOS 的 Bash 为例。Windows 可用 Flutter 常规开发命令；使用 Bash 脚本时让 SDK 路径与命令处在同一个环境中。**从含 `pubspec.yaml` 的目录运行**。把示例路径换成实际安装位置：

```bash
export FLUTTER_ROOT="$HOME/sdk/flutter"
export ANDROID_HOME="$HOME/Android/Sdk"
export JAVA_HOME="$HOME/sdk/jdk-21"
export PATH="$FLUTTER_ROOT/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
# 只在从 ZIP 解压后丢失执行权限时需要这一步
chmod +x android/gradlew tools/*.sh
flutter doctor -v
flutter pub get
```

如果 `flutter doctor` 提示许可或 SDK 缺失，先按提示安装并检查 `flutter doctor --android-licenses`。工程关闭了 Android SDK 自动下载。`android/local.properties` 是本地路径文件，不能提交。切换 SDK 后如有旧路径，请更新 `sdk.dir` 与 `flutter.sdk`。

## 2. 开发和验证

根据需要选一条，不必依次执行：

```bash
./tools/check-engine.sh     # 纯 Java：12 种算法自检及 757 行双向参考向量
./tools/check.sh            # 再加格式检查、Flutter 分析、模型和组件测试
./tools/check.sh --android  # 全部检查，含 Android 原生测试
flutter run                 # 在连接的 Android 设备或模拟器上调试
```

[`check.sh`](../tools/check.sh) 串行运行 Flutter 测试，Gradle 也只开一个 worker；`--android` 使用分阶段配置，只编译测试所需的原生模块，不需要预先构建 APK。Robolectric 4.14.1 首次运行会下载 API 24、35 测试运行时。若已缓存可设置 `ROBOLECTRIC_SDK_DIR` 为存有对应 `android-all-instrumented-*.jar` 的**绝对目录**。这只替代 Robolectric 的运行时下载，Gradle 和 pub 的依赖仍须单独就绪。

单独定位问题：

```bash
dart format --set-exit-if-changed --output=none lib test
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test/core
flutter test --no-pub test/studio_test.dart --name 'Tap|Motion'
```

- Android 报告：`build/app/reports/tests/testDebugUnitTest/index.html`；XML 位于 `build/app/test-results/testDebugUnitTest/`。
- 测试固定读取 [2.1.0 步骤图](example-steps.png) 与 [两页图集](../examples/quickstart.zip)，不要在每次测试前重新生成。可选旧版 ZIP 放在 `android/test_data/`，分别命名 `legacy.zip`（1.2）、`v2.zip`（2.0.0）、`v21.zip`（2.1.0）。没有这些文件也可以运行基础套件；只有对应的额外检查会省略。
- 如要导出界面截图，先跑原生测试生成 `android/app/build/samples/`，再把 `TEST_SHOTS` 指向已有输出目录、`TEST_FONTS` 指向含 `Regular.otf` 和 `Bold.otf` 的字体目录。低内存环境可用 `--name` 分组运行，不设置这两个变量也能做常规测试。测试字体不随项目分发。

## 3. 生成发行 APK

### Windows 自动准备工具链

在 Windows 上可运行仓库内的 PowerShell 脚本。它从官方地址下载 Flutter 3.50.2 和 Android Command-line Tools，并在 `tools/.sdk/` 安装本地 SDK（该目录已加入忽略规则）；需要 Java 17+ 和网络连接。

```powershell
powershell -ExecutionPolicy Bypass -File tools/build-windows.ps1
```

脚本执行 Flutter 分析、测试，并构建 ARM64 / ARMv7 分架构发行 APK。产物位于 `build/app/outputs/flutter-apk/`。仓库的 GitHub Actions「Windows release build」也可手动触发，成功后会提供 14 天有效的 APK 构建产物。

### 分阶段构建（本仓库验证方式）

```bash
# llvm-strip 已在 PATH 时不用设置 STRIP
export STRIP="$(command -v llvm-strip)"
./tools/stage-release.sh
```

如果系统命令是 `llvm-strip-19`，可设置 `STRIP` 为它的完整路径。脚本先用 Flutter 编译 ARM64 和 ARMv7 的 AOT，提取同一引擎版本的库，再用 Gradle、R8 和资源裁剪打包。两个阶段串行执行，不复制第二份业务代码。默认使用仓库里的 Wrapper；已有 Gradle 9.3.1 可设置 `GRADLE_CMD=gradle`。

输出均**未签名**，还不能直接安装：

```text
build/app/outputs/apk/release/
├── app-arm64-v8a-release-unsigned.apk
└── app-armeabi-v7a-release-unsigned.apk
```

### Flutter 插件方式

安装匹配的 NDK 后，也可使用标准 Flutter 插件与 Android Studio。仓库没有替你配置发行签名，发布前请在本地配置自己的签名并核验产物。

```bash
flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm
```

## 4. 签名与安装

**仓库不包含原发行者的签名私钥或密码。** 自行发行需使用自己的密钥，在仓库外保存并离线备份。`StepEnvelope` 中公开的格式密钥与安装签名无关。另一把密钥不能覆盖同包名的原发行 APK；测试时建议使用单独的应用 ID 或另一台设备。

以下示例使用已创建的本地 keystore，密码在工具提示时输入，不写进脚本。ARMv7 请替换输入输出文件名。

```bash
mkdir -p build/signed
zipalign -f -P 16 4 \
  build/app/outputs/apk/release/app-arm64-v8a-release-unsigned.apk \
  build/signed/arm64-aligned.apk
apksigner sign --ks "$HOME/.android-keys/image-obfuscator.jks" \
  --out build/signed/arm64.apk build/signed/arm64-aligned.apk
apksigner verify --verbose --print-certs build/signed/arm64.apk
zipalign -c -P 16 4 build/signed/arm64.apk
```

## 发版前

- 同步 [`pubspec.yaml`](../pubspec.yaml) 的 `version`、[`android/app/common.gradle`](../android/app/common.gradle) 的 `versionCode` / `versionName` 以及 [`lib/main.dart`](../lib/main.dart) 的 `appVersion`。常规插件和分阶段构建必须指向同一版本。
- 在目标设备上检查相册/分享顺序、带步骤图 ZIP 的还原、横竖屏和系统减少动画选项。记录**实际发布文件**的 SHA-256，不要套用其他构建的摘要。
- 源码只提交到 Git；签名 APK 和本次的校验文件作为 Release 附件上传，不要上传 keystore、密码、`local.properties` 或个人样图。
