# 围城余生 · This Plague of Ours

[在线游玩](https://cfngc4594.github.io/this-plague-of-ours/) · [下载最新版 APK](https://github.com/cfngc4594/this-plague-of-ours/releases/latest/download/this-plague-of-ours.apk) · [历史版本](https://github.com/cfngc4594/this-plague-of-ours/releases)

Android 版支持 Android 7.0 及以上的 ARM 设备（32 位和 64 位）。更新时直接安装新版 APK，即可保留本机存档。网页和 Android 应用各自保存游戏进度。

## 开发与发布

使用 Godot 4.7.2 打开 `project.godot`。项目结构与测试方法见[架构文档](docs/ARCHITECTURE.md)。

推送到 `main` 后，[Publish game](https://github.com/cfngc4594/this-plague-of-ours/actions/workflows/publish.yml) 会运行测试，导出网页和 APK。构建成功后，GitHub Pages 部署网页，GitHub Releases 发布签名 APK。也可以在 Actions 中选择 `main` 手动构建。

工作流用运行编号作为 Android 版本号，发布标签为 `android-<编号>`。请保留工作流文件名、应用包名和签名密钥，确保后续版本可覆盖安装。

Android 导出预设生成未签名的 APK。签名任务从仅允许 `main` 部署的 `android-release` 环境读取 `ANDROID_KEYSTORE_BASE64`（Base64 编码的 PKCS#12 密钥库，别名 `release`）和 `ANDROID_KEYSTORE_PASSWORD`。请单独备份密钥库和密码，勿提交到仓库。
