# Luminar Neo MCP for macOS

[English](README.md) · [MIT 许可证](LICENSE) · [示例配方](Recipes)

在 Codex 里用自然语言描述修图目标。这个 Swift 服务通过 macOS 辅助功能操作 Luminar Neo 的原生工具，通过 ScreenCaptureKit 返回照片预览。修改会保留在 Luminar 的“编辑”列表中，你可以随时接手微调。

> 给这张风景照做一个副本。提亮河边的暗部，保留山顶的云雾，先让我看前后对比。等我选好版本再导出。

这是独立的非官方项目。使用者需要自行安装 Luminar Neo。服务不直接修改图库数据库，也不调用软件内置的聊天助手。

## 适配范围

- 已测试 Apple Silicon Mac、macOS 27.3、Swift 6.4.4 的 Swift 5 语言模式，以及 **Mac App Store 版 Luminar Neo 1.29.1 简体中文界面**。
- 当前程序按安装位置 `/Applications/Luminar Neo.app` 和应用标识 `com.skylum.luminarneomas` 识别软件。其他发行版本、界面语言或升级后的控件可能不同。
- 实拍 JPEG 验证覆盖开发、增强 AI、结构 AI、风景、参数读回、预览、撤销和原尺寸导出。RAW 显影及人像工具尚待实拍验证。
- 操作依赖图形界面。请保持单张照片窗口可见，处理时避免同时切换照片。

## 构建并接入 Codex

准备带有较新 macOS SDK 的 Apple 开发工具、Swift、用于测试的 Python 3 及 Codex CLI。服务运行时只使用系统框架。

```sh
git clone https://github.com/ruoshuqiu-plasmas/luminar-neo-mcp.git
cd luminar-neo-mcp
./build.sh
codex mcp add luminar_neo -- "$PWD/build/luminar-neo-mcp"
codex mcp get luminar_neo
```

构建脚本会编译、核对本地签名并测试 MCP 工具发现、参数校验和配方结构。默认测试不启动 Luminar，也不需要照片。上述注册命令使用构建产物的绝对路径，请保留目录。其他 MCP 客户端可以把可执行文件配置为无参数的 stdio 服务。

1. 在 Luminar 里打开一张照片。在 macOS“隐私与安全性”中核对启动服务的宿主是否有辅助功能权限。图像预览还需要屏幕录制权限。终端和桌面客户端可能分别需要授权。
2. 新开一个 Codex 对话，先说“调用 luminar_status，告诉我当前的照片和权限状态，先别修改”。
3. 第一次修图建议提供本机或已挂载网络共享中的图片绝对路径，要求创建独立副本。

移除注册可运行 `codex mcp remove luminar_neo`，已有照片及工作副本会保留。其他客户端设置见 [Codex MCP 指南](https://developers.openai.com/codex/mcp/)。

## 13 个工具

| 操作 | 工具 | 使用要点 |
| --- | --- | --- |
| 查看状态 | `luminar_status` | 读取应用、当前文件名和授权状态 |
| 新建工作文件 | `luminar_prepare_copy` | 传入绝对路径 `path`，返回独立副本文件名 `photo` |
| 创建虚拟副本 | `luminar_virtual_copy` | 核对胶卷条同名缩略图数量，手动确认激活版本 |
| 查看画面 | `luminar_preview` | 返回当前缩放比例下的照片区域 |
| 前后对比 | `luminar_compare` | 返回工作文件缩略图与当前效果 |
| 读取已用工具 | `luminar_edits` | 查看编辑顺序及已展开的参数 |
| 查看参数 | `luminar_inspect` | 读取控件名称、范围、子分组及可用状态 |
| 修改单个面板 | `luminar_adjust` | 写入绝对值，逐项读回 |
| 复用参数 | `luminar_recipe` | 每次对一张照片依次应用 1 至 6 组调整 |
| 查看遮罩 | `luminar_masking` | 展开并列出选项，绘制和选区仍需手动操作 |
| 查看完整效果 | `luminar_finish` | 退出较早的调整步骤，恢复后续效果并读取列表 |
| 撤销 | `luminar_undo` | 请求一次原生撤销，再检查预览和记录 |
| 导出 | `luminar_export` | 调用原生保存窗口并核对单张原尺寸 JPEG |

## 调整示例

先用 `luminar_inspect` 查看滑块范围。调用 `luminar_adjust` 时，把下方示例文件名换成工作副本返回的 `photo`。

```json
{
  "photo": "Neo-1234ABCD-landscape.jpg",
  "tool": "develop",
  "values": { "exposure": 0.25, "highlights": -20, "shadows": 18 }
}
```

- 调整现有记录时用 `existing: true`，会选择最上方匹配的记录。默认从“工具”进入，可能增加同名记录。修改较早的工具时，后面的效果可能暂时隐藏。调用 `luminar_finish` 后再判断整张照片。
- [山间薄雾](Recipes/misty-landscape.json) 和 [蓝调时刻](Recipes/blue-hour.json) 提供两组配方。将实际的 `photo` 字段加到配方顶层，交给 `luminar_recipe`。若照片没有识别到天空，天空增强滑块可能不可用。执行中断时先检查已完成的调整，避免重复叠加。
- 工作副本保存在 `~/Pictures/Luminar MCP/Inputs/`，请保留仍被图库引用的文件。普通图库照片需要显式传入 `edit_in_place: true` 才能调参或撤销。同名虚拟副本共用原文件，仅凭标题无法区分当前版本。
- 导出时选择单张、JPEG、原始尺寸，目标设为 `~/Pictures/LuminarNeoExportStaging/`。质量、锐化和色域等沿用软件设置。如果选项或保存目录不匹配，工具可能停在对话框。遇到超时先查看文件夹。
- 服务通过本机标准输入输出通信。返回给 MCP 客户端的文件名、元数据及预览可能进入模型上下文，请根据照片隐私要求选择素材。

## 许可

本项目以 [MIT 许可证](LICENSE) 发布。仓库仅包含接入程序、文档、测试和示例参数。Luminar Neo 及相关商标归各自权利人所有。仓库不含 Skylum 软件文件和照片。
