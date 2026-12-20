# MiaoPrint

轻量、免登录、完全离线的 iOS 喵喵机（Paperang P2 / P1）原生蓝牙热敏打印 App。

## 核心特性
- **真·免登录直连**：基于原生 `CoreBluetooth` 直连喵喵机 BLE 透传通道，无需注册官方账号、零广告、纯离线运行。
- **P2 300dpi 原生支持**：默认 576px 宽（72 字节/行），并支持一键切换 P1（384px / 200dpi），完整实现 Paperang 封包与 `0x35769521` CRC32 校验。
- **Markdown 排版打印**：离线内置 GFM Markdown 渲染器（支持标题、粗斜体、待办清单、表格、代码块、引用、分割线、小票边框与日期栏），支持所见即所得热敏预览。
- **图片与剪贴板打印**：支持相册、剪贴板粘贴、相机拍照，内置 Atkinson / Floyd-Steinberg / Bayer / 锐利阈值四种二值化算法及亮度、对比度、90° 竖打、反色调节。
- **二维码 / Wi-Fi 码 / 条形码**：最近邻无损渲染，附带标题与说明文字。
- **内置 BLE 诊断页**：实时列出已发现的全部 GATT Services/Characteristics，支持手动切换读写通道、写入模式、分包大小、CRC 种子，并可一键复制完整收发日志。

## 构建说明
使用 XcodeGen + GitHub Actions (`macos-15`) 自动编译并打包无签名 `.ipa`：

```bash
xcodegen generate
xcodebuild archive -project MiaoPrint.xcodeproj -scheme MiaoPrint -configuration Release -destination 'generic/platform=iOS' -archivePath build/MiaoPrint.xcarchive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```
