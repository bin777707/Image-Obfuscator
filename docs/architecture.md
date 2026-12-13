# 源码导览

[首页](../README.md) · [构建与测试](build.md) · [格式和接口](format.md)

底栏有四个入口，但不是四份独立数据。**处理**和**步骤**共享同一份编辑会话，**阅读**有自己的图集，**关于**按需打开许可索引。全尺寸像素和 ZIP 流留在 Android 侧，不经 Flutter 通道往返。

```text
lib/main.dart                 应用入口、主题与页面选择
    │
    ├─ ui/ + features/        控件、操作表单、页面
    ├─ core/                  值对象、排序规则、许可索引
    └─ app/studio.dart        会话、用户意图与异步任务
          │  MethodChannel: org.offline.pixelshuffle/studio2
          ▼
     MainActivity             picker、分享、保存、任务调度
          └─ Workbench        编辑会话、阅读队列、回放与导出
               ├─ Pictures / PixelEngine    解码、方向、缩放、像素运算
               ├─ Steps / RecipePng / StepEnvelope    步骤与步骤图
               └─ Album                     ZIP 扫描、页面和有序输出
```

## 想改什么，从哪里读？

| 改动 | 入口 |
| --- | --- |
| 主题、四页导航、横屏侧栏 | [main.dart](../lib/main.dart)、[navigation.dart](../lib/app/navigation.dart)、[布局](../lib/ui/layout.dart) |
| 通用按键、分段选择、减少动画 | [controls.dart](../lib/ui/controls.dart)、[motion.dart](../lib/ui/motion.dart) |
| 会话、系统分享、处理任务、导出请求 | [Studio](../lib/app/studio.dart)；查看 `boot`、`work`、`scan`、`runSingle` 与 `beginReading` |
| 数据和选择规则 | [models.dart](../lib/core/models.dart)：`Plan`、`Op`、`QueueOrder`、`TapOrder`、`Volume`、`ZipName` |
| 单张/多张编辑器 | [处理页](../lib/features/editor/editor_page.dart)、[预览和选图](../lib/features/editor/media_tray.dart)、[步骤编排](../lib/features/editor/step_composer.dart)、[算法设置](../lib/features/editor/operation_editor.dart) |
| 选图、拖放、点选顺序 | [缩略图条](../lib/features/queue/queue_strip.dart)、[排序页](../lib/features/queue/organizer.dart) |
| 记录、步骤图、试错、打包 | [历史](../lib/features/history/history_page.dart)、[回放](../lib/features/history/playback.dart)、[试错](../lib/features/trial/trial.dart)、[导出表单](../lib/features/export/export_sheet.dart) |
| 阅读与缩放 | [入口](../lib/features/reader/reader_page.dart)、[图集页](../lib/features/reader/comic_view.dart)、[放大页](../lib/features/reader/zoom_page.dart) |
| 关于、许可 | [关于](../lib/features/about/about_page.dart)、[索引与缓存](../lib/core/notices.dart)、[组件列表与原文](../lib/features/about/licenses.dart) |

`lib/app/`、`lib/ui/` 和 `lib/features/` 通过 `part` 属于 `main.dart` 的同一 Dart 库，共用私有 UI 辅助函数。新增页面要在入口登记 `part`。`lib/core/` 下两个文件是独立库，模型不引用 Widget。目录划分不要求代码生成或额外状态管理依赖。

## Android 层

文件都在 [`android/app/src/main/java/org/offline/pixelshuffle/`](../android/app/src/main/java/org/offline/pixelshuffle/)。

| 类 | 职责与边界 |
| --- | --- |
| [MainActivity](../android/app/src/main/java/org/offline/pixelshuffle/MainActivity.java) | 系统文件选择、分享收件、结果回调；单线程执行耗时任务，按 `ticket` 取消。 |
| [Workbench](../android/app/src/main/java/org/offline/pixelshuffle/Workbench.java) | 解析通道数据，分别维护 `queue` 和 `reading`。只有当前聚焦行长期持有全尺寸编辑帧。 |
| [Pictures](../android/app/src/main/java/org/offline/pixelshuffle/Pictures.java) | 解码、EXIF 方向、像素上限、预览与 PNG / JPG 输出。JPG 编码后再解码可能丢失数据。 |
| [PixelEngine](../android/app/src/main/java/org/offline/pixelshuffle/PixelEngine.java) | 纯 Java，输入和输出都是非预乘 `0xAARRGGBB`。不写入源数组，正向和逆向按相反次序应用各轮。 |
| [Steps](../android/app/src/main/java/org/offline/pixelshuffle/Steps.java) | 命令、计划、历史光标和重放。格式切换不是可逆像素操作。 |
| [Album](../android/app/src/main/java/org/offline/pixelshuffle/Album.java) | `content://` 流和 ZIP 条目。扫描与输出分离；不会将条目名当成本地路径解压。 |
| [RecipePng](../android/app/src/main/java/org/offline/pixelshuffle/RecipePng.java) · [StepEnvelope](../android/app/src/main/java/org/offline/pixelshuffle/StepEnvelope.java) | 可视海报、iTXt 记录、格式与大小校验、PS2 封装以及旧明文读取。 |

### 从四张图到一个 ZIP

1. `MainActivity.uris` 从一个 Intent 中取一组有序的 `content://`，同一次去重。Flutter 先接收冷启动的 `initial` 与 `following`，再按 FIFO 接收后续分享。分两次主动导入同一张图，仍保留两行。
2. `Studio.scan` 请求原生层扫描。ZIP 内按路径自然排序、滤掉有效步骤图后再编号。替换失败不丢失原队列。行的内部 `id`、展示给人的 `ordinal` 和最终页码是三个不同值。
3. `Organizer` 在副本上编辑。确认点选 `#4 → #3 → #1` 后，`QueueOrder.selected` 返回的是已选 **ID** 序列，不是名称或页码。只有一张被勾选时用 `focus` 切换到那一张的历史。
4. `runBatch` 调用 `prepare`。`Album.prepare` 可按物理顺序减少重复读取，结果按请求顺序放回；跳过坏图后只为成功页生成 `ordinals`。`Album.writePages` 按最终页序写入 ZIP，避免依赖阅读器重新排序。
5. `beginReading` 走独立 `read` 队列。手选的步骤图优先于包内步骤图；补齐种子后取逆向方案。`ComicView` 只请求可见页与邻页，跳页时会取消无用请求。与批量结果不同，首次阅读不把所有页面都预先处理一遍。

### 容易破坏兼容性的地方

- `Image-Obfuscator` 是仓库和 Gradle 工程名。Dart 包名 `image_shuffle`、Android 命名空间 `org.offline.pixelshuffle`、应用 ID `org.offline.pixelshuffle.studio21`、通道名和步骤图标记各有用途，不能全局替换。
- `Op.seed == null` 表示缺失值，空字符串是有效输入。多步共用的种子编号只需补填一次。`sameAs` 比较步骤语义，不比较随机密文。
- 单张在当前画面上执行；批量从原图执行；泛用试错只在用户采用时提交。历史存命令与光标，切换焦点会重放，取消操作不得损坏上次已提交的结果。
- 许可列表来自 Flutter 构建生成的 `NOTICES.Z`，按需在后台解析，不要硬编码数量。相同请求复用 Future，失败后可以重试；只缓存最近三个组件的详情。

## 对应的测试

| 路径 | 覆盖内容 |
| --- | --- |
| [test/core](../test/core/) | 方案、排序、文件名和许可原文一致性 |
| [test/studio_test.dart](../test/studio_test.dart) | 注册 [6 组组件用例](../test/features/)，共享[模拟平台通道](../test/support/widget_host.dart)；用例文件不单独执行 |
| [test/engine](../test/engine/) | Java 自检与历史 JavaScript 参考向量；列顺序见 [EngineTest.java](../test/engine/EngineTest.java) |
| [Android 测试](../android/app/src/test/java/org/offline/pixelshuffle/) | `StudioFixture` 提供内存文件服务。`StudioTest`、`AlbumTest`、`FileContractTest`、`RecipeTest`、`ExampleTest` 按职责分组，`Api24Test` 覆盖最低系统版本。 |
