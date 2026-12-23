# 星火游戏厅 · StarArcade

Flutter 桌面游戏厅，包含离线游戏资源、配图和 macOS / Windows 模拟器核心。游戏来源与许可见 `assets/licenses/` 和 `fc/assets/Sources.txt`。

## 获取完整项目

超过 GitHub 普通 Git 单文件限制的 macOS FBNeo 核心使用 Git LFS 保存。克隆前安装 Git LFS：

```sh
brew install git-lfs
git lfs install
git clone https://github.com/madsinianhuiyi/mylikegames.git
cd mylikegames
git lfs pull
flutter pub get
```

Windows 请先安装 Git LFS，再执行相同的克隆和资源拉取命令。不要仅下载仓库 ZIP 替代 Git LFS 拉取。

游戏资源保留原有路径；已打包的 `.app`、构建缓存和发行 ZIP 不提交到源码仓库。

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
