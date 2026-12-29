# 应用图标

原始图像通过 `gemini-search` 的 `generate_image` 工具生成。

- `app_icon_source.jpg`：保留的 Gemini 原始输出。
- `app_icon.png`：1024 × 1024、不透明的 PNG 主图，背景色为 `#10483D`。
- `app_icon_foreground.png`：透明背景的前景，供 Android 自适应图标与主题色图标使用。

使用以下命令重新生成各平台资源：

```sh
uv run --python 3.12 tool/generate_app_icons.py
```

脚本通过内联依赖声明安装固定版本的 Pillow，无需修改 Flutter 依赖。
生成过程清理原始 JPEG 的压缩噪点，并将颜色统一到应用主题；保留生成图的轮廓。

Android 同时提供各密度的传统图标、Android 8 起的自适应图标，以及 Android 13 起的
单色主题图标。iOS 使用无透明通道的方形图片，macOS 和桌面端单独处理圆角与留白。
Linux 将图标通过 GResource 嵌入程序；Web 只更新现有的图标文件。
