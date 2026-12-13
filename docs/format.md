# 步骤 PNG、ZIP 与 Android 文件接口（应用 2.1.1）

[首页](../README.md) · [使用指南](usage.md) · [源码导览](architecture.md)

## 步骤图的两层内容

`step.png` 是标准 PNG。普通看图软件能显示人类可读的正向步骤、逆向操作和种子提示。应用不做 OCR，而是读取 `IHDR` 之后的 `iTXt` 记录。**指令、轮数、方向、格式、种子引用及已嵌入的种子值作为一个整体加密**。不保存源图片像素、文件路径或用户标识。普通处理结果不带此记录。

| 导出设置 | 图面 | 加密数据内 | 导入时 |
| --- | --- | --- | --- |
| 嵌入开，显示关（默认） | 只标「已内嵌」，不绘制种子值或种子值列表 | 步骤 + 实际种子 | 自动读取 |
| 嵌入开，显示开 | 额外绘制可见种子，过长时用省略号 | 步骤 + 完整种子 | 自动读取 |
| 嵌入关 | 只给出种子编号及补填提示 | 步骤 + 编号和 `null` 占位 | 每个缺失编号填一次 |
| 无种子 | 无种子 | 步骤 + 空种子表 | 无需填写 |

关闭「内置步骤图」后，ZIP 中没有 `step.png`，也不会另藏一份指令。种子既不是步骤图的加密密钥，也不是解密口令。丢失未嵌入的种子，应用无法找回或判断输入是否正确。

## PS2 封装与边界

- 使用与旧版相同的 `PixelShuffleSteps` 关键字，压缩标志、压缩方法为 0，语言及翻译关键字为空。`iTXt` 正文不再是明文 JSON。新写入的正文仅为 `PS2:` 版本标记与无换行的标准 Base64。Base64 只为适配 PNG 文本块，**加密在编码之前完成**。
- [StepEnvelope](../android/app/src/main/java/org/offline/pixelshuffle/StepEnvelope.java) 使用 Android 平台 `AES/GCM/NoPadding`，256 位共用格式密钥，每次由 `SecureRandom` 生成 96 位随机 nonce，128 位认证标签。将 `iTXt` 记录头与版本前缀作为附加认证数据。包体顺序为 nonce、密文、认证标签。相同内容多次导出的密文不同。
- [RecipePng](../android/app/src/main/java/org/offline/pixelshuffle/RecipePng.java) 校验 PNG 签名、块长度、CRC、唯一记录、图像数据和结尾。验证封装版本、长度和规范 Base64，在 GCM 验证通过后才解析 UTF-8 和步骤结构。篡改 nonce、密文或标签，即使重算对应 PNG 块 CRC 也会被拒绝。不会把失败的 PS2 记录当作旧明文再次尝试，也不会在加密失败时回退到明文导出。
- 兼容历史 `step.png`、`steps.png` 和本程序写出的已改名图片。旧 `iTXt` 中的 JSON 对象只走旧的严格结构校验；旧数据没有 GCM 认证，重新导出自动升级。因支持旧格式，不能以「可导入」认定来源可信。**2.0 及更早版本不能自动读取 PS2。**
- `StepEnvelope` 里的共用格式密钥是为了离线、跨设备、无额外口令地读取。这里防止的是一般元数据查看器直接读到明文，不是对持有应用、源码或密钥的人保密。GCM 只认证机器记录，不给海报像素或 ZIP 中每张图片作身份签名。可见说明仍可人工阅读。请不要使用敏感凭据。

### 解密后的内部结构

兼容的逻辑结构仍为 `org.offline.pixelshuffle.steps` v1。支持 `initialFormat` 为 `PNG` 或 `JPG`，步骤为单独格式切换或算法变换。算法白名单：`gilbert`、`snake`、`zorder`、`spiral`、`diagonal`、`block`、`axes`、`shear`、`channel`、`password`、`light`、`strong`。方向为 `encode` 或 `decode`，每项轮数 1–5。不执行文件中的脚本、命令或自定义算法。`seedRef: 0` 为无种子；正整数从 1 开始指向去重的种子表。相同种子可供多步共用。`null` 表示刻意省略，绝不是空字符串。

反向还原按相反顺序执行所有变换，翻转各自方向，保留轮数和种子；跳过不可逆的格式切换，默认输出 PNG。一个两轮操作不等同于两个各一轮的操作。至多 128 项且至少包含一次变换。单个内嵌种子最长 2048 个 UTF-16 代码单元，内部 UTF-8 最多 256 KiB，整张步骤图最多 24 MiB。删除元数据、截图、转存或重新压缩可能导致无法导入。

[2.1.0 兼容性步骤图样本](example-steps.png) 使用分块打乱、行列置换和 RGB 通道混淆。后两项共用同一个图面隐藏的演示种子。仓库内的 [quickstart.zip](../examples/quickstart.zip) 含灯塔和帆船两页，沿用该样本。旧版 2.1.0 的独立演示 ZIP 则有四页。两者都可以直接还原。

下面是**省略种子**时的逻辑示意，不是直接写入 PNG 的文本。两次变换引用同一个缺失值，导入时只补填一次。

```json
{
  "kind": "org.offline.pixelshuffle.steps",
  "version": 1,
  "initialFormat": "PNG",
  "steps": [
    {"algorithm": "axes", "direction": "encode", "rounds": 2, "seedRef": 1},
    {"algorithm": "channel", "direction": "decode", "rounds": 1, "seedRef": 1}
  ],
  "seeds": [null]
}
```

## ZIP 命名、页码与读取

例如导入 A、B、C、D，移动 D 到最前面并取消 B；在「压缩包名称」输入 `山海 · 第一卷`，建议保存名即 `山海 · 第一卷.zip`。内容顺序为：

```text
step.png    可选；不计入页码
1.png       D 的结果
2.png       A 的结果
3.png       C 的结果
```

- [ZipName](../lib/core/models.dart) 和 [MainActivity.zipTitle](../android/app/src/main/java/org/offline/pixelshuffle/MainActivity.java) 对名称做两端清理、大小写无关的重复 `.zip` 后缀规范化和有效性校验。名称主体不超过 220 个 UTF-8 字节。不允许以点号开头或结尾，不允许路径分隔符、控制字符、误导性双向控制符或 `:*?"<>|` 等字符。默认建议名 `图片合集.zip`。用户仍可在系统窗口更名；系统可能针对重名自动追加序号。
- 外层文件名通过 `Intent.EXTRA_TITLE` 传给 Android 文档提供者，MIME 为 `application/zip`。不把用户输入的名称拼作路径或写入 ZIP 条目。普通图片、独立步骤图和单页导出不使用 ZIP 命名输入框。
- 物理写入顺序与最终页码相同。格式选 JPG 时页面后缀为 `.jpg`。同一套 `Album.writePages` 负责单张、批量结果和阅读器的重新打包。单张直接写入已提交的画面和当前光标以前的步骤，不重复执行编排。阅读器按页生成并串流打包，默认不带步骤图。
- 打开图集时，读取原始 `content://` 流，不用 ZIP 条目名作为本地文件路径。按包含路径的完整文件名自然排序，`2.png` 在 `10.png` 之前，也能读 `0001.png`。由记录而非仅凭文件名触发处理。相同操作的多张加密步骤图，按解密后的语义判断是否相同，不比较随机密文。有冲突需要指定独立步骤图。

## Android 接口与导入次序

- Android 13+ 优先 `MediaStore.ACTION_PICK_IMAGES`。多选时一并发送 `EXTRA_PICK_IMAGES_IN_ORDER`，由支持此参数的选择器按用户点击先后返回；不可用时回退 `ACTION_GET_CONTENT`。文件与压缩包用 `ACTION_OPEN_DOCUMENT`，可多选；专用步骤图入口为单选 `image/png`。保存用 `ACTION_CREATE_DOCUMENT`。系统不保证所有文件提供者都能提供点击历史，应用不会凭 URI 字符串或元数据猜测顺序。
- 处理 `ACTION_SEND`、`ACTION_SEND_MULTIPLE` 的 `image/*` 和常见压缩包 MIME 时优先信任 `EXTRA_STREAM`，处理文件选择器结果时优先使用 `ClipData`。只有一个字段包含多项、另一个是单个封面时采用完整列表，不拼接两套列表。`ACTION_VIEW` 打开压缩包时使用 `data`。每次只接受 `content://` 来源，按首次出现顺序去重；相同文件分两次主动追加则保留两行。普通图进处理队列，识别出的压缩包分享进入独立阅读器。冷启动期间 `initial` 附带 `following`（若有）；处理和选择器忙时到达的后续分享按先后排队。
- **导入号**是当前会话该队列中已接收图片的位置，从 1 开始。每个 ZIP 在对应位置展开，内部按路径自然排序。过滤步骤图后再分配导入号；单独导入步骤图不占号，追加接着编号。清空队列或成功替换来源才重新从 1 编号。扫描失败或取消不提交。阅读队列、处理队列各自计数，文件同名不影响识别。
- **输出页码**由应用内确认的选中 ID 序列决定，和导入号分开。`prepare` 的 `ordinals` 数组按输出顺序保存每页在原队列中的导入号。批量处理中跳过坏图时只记录成功项，不能用计划输入的第 k 项推测实际第 k 页。比如请求 `6,2,4,3,5,1`，若第 2 号图片损坏，结果显示及 ZIP 编号 `1..5` 依次对应 `6,4,3,5,1`。图集回放保留当时的输入 ID 序列。PNG、步骤图和 ZIP 中不写原文件名、URI 或会话 ID。
- 选图页显式「按文件名」时按显示名称比较，英文字母忽略大小写、连续十进制数字按数值比较，平手按原始导入号。「点选排序」只改变选中的槽位，保持未选项位置。建议需要严格顺序时先确认紫色页码再处理。
- 例如外部 Android 应用已有带临时读取权限的非空 `ArrayList<Uri> uris` 时：

```java
Intent share = new Intent(Intent.ACTION_SEND_MULTIPLE)
    .setType("image/*")
    .setPackage("org.offline.pixelshuffle.studio21")
    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    .putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris);
ClipData clip = ClipData.newUri(getContentResolver(), "images", uris.get(0));
for (int i = 1; i < uris.size(); i++) clip.addItem(new ClipData.Item(uris.get(i)));
share.setClipData(clip);
startActivity(share);
```

Flutter 与本机工作线程仍用 `org.offline.pixelshuffle/studio2`。`scan` 的 `workspace` 标记请求自动聚焦唯一勾选项；`focus` 在切换图片时保存或重放小型历史。`batch` 仅为处理队列在通道内的历史名称，`read` 为独立阅读队列，不是两个编辑页面。仅传命令、缩略图、步骤和临时编号，不在通道中传整本 ZIP。`export` 的 `keys` 表示加密记录是否含实际种子，`showKeys` 仅决定图面可见性；`attach` 只决定打包是否带图，`zipName` 只决定文档建议名。
