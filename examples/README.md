# 两页还原示例

下载 [quickstart.zip](quickstart.zip) 的原文件。在应用中选择「阅读 → 打开 ZIP / CBZ」，直接打开它。无需解压或补填种子。

| ZIP 条目 | 还原后 |
| --- | --- |
| `step.png` | [2.1.0 固定步骤样本](../docs/example-steps.png)，不算页码 |
| `1.png` | 海岬灯塔 · 352 × 182 |
| `2.png` | 湖上帆船 · 352 × 176 |

两张原图取自项目内置插画，先缩小，再执行分块打乱（混淆 1 轮）、行列置换（混淆 2 轮）和 RGB 通道混淆（解混淆 1 轮）。步骤图内的值只用于演示，**不是保密凭据**。

[`ExampleTest`](../android/app/src/test/java/org/offline/pixelshuffle/ExampleTest.java) 会实际扫描该包、逆向还原并核对两页 ARGB 摘要。请不要随意覆盖样本，否则会失去旧版兼容性测试的作用。

[返回首页](../README.md) · [制作自己的图集](../docs/usage.md)
