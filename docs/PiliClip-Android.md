# PiliClip 项目协作规范

先核对 `Aheiw/piliclip` 远端提交与 `pubspec.yaml`，保留统一任务页。不要用旧项目目录打包。

## 项目基础

- 项目是 Flutter 应用，版本必须使用 `Flutter 3.47.9`。
- Dart 版本随 Flutter SDK 提供，当前要求为 `Dart 3.13.x`。
- `pubspec.yaml` 中的 Flutter 版本约束是构建依据，不要随意升级或降级。
- Android 发布构建使用 JDK 17。

## 本地 Android 构建

Windows 本地构建必须使用仓库脚本：

```powershell
.\scripts\build_android_release.ps1 -Arm64
```

脚本会自动完成以下工作：

1. 使用 `D:\dsh\tools\bin\flutter.cmd` 或检测到的 Flutter 3.47.9。
2. 将 Flutter 用户目录、Pub 缓存、Gradle 缓存和临时目录放到 D 盘，避免默认 AppData 权限或空间问题。
3. 执行 `flutter pub get`。
4. 按 `.dart_tool/package_config.json` 定位 `material_ui`，排除 iOS 专用补丁。
5. 指定 `-Arm64` 时仅构建 Android arm64-v8a。
6. 输出生成的 APK 绝对路径。

不要直接执行 `flutter build apk`。这个项目依赖 Flutter SDK 和 `material_ui` 的本地补丁，直接构建会出现旧 API 不兼容错误。

仓库中的 `lib/scripts/patch.ps1` 是 CI 脚本，它依赖 `FLUTTER_ROOT` 和 `GITHUB_WORKSPACE`。本地开发应使用 `scripts/build_android_release.ps1`，或者先正确设置这两个变量再调用 CI 脚本。

可以通过参数覆盖工具路径：

```powershell
.\scripts\build_android_release.ps1 -FlutterCommand "D:\dsh\tools\bin\flutter.cmd"
```

## 修改代码前后的检查

- 修改下载逻辑后，确认音频下载最终生成 `.mp3`，并检查 FFmpeg 返回码和输出文件大小。
- 离线缓存完成列表必须支持单选、多选、长按进入选择和批量删除。
- 页面文案统一使用“离线缓存”，不要恢复为旧的“缓存与下载”文案。
- 修改 Dart 后运行针对性测试和 `flutter analyze`。
- 下载测试运行 `flutter test test/download_panel_test.dart test/clip_record_test.dart test/clip_download_test.dart`。真机验收检查我的页入口、已完成音频多选删除以及实际文件编码。
- 提交前运行 `git diff --check`。
- 不要把 Pub 缓存目录、构建产物、签名文件或本机路径配置提交到 Git。

## 变更范围

- 保持现有页面结构、状态管理和本地命名风格。
- 不要用 `git reset --hard`、`git checkout --` 或其他方式覆盖用户已有改动。
- 只修改完成任务所需的文件，构建时对 Pub 缓存的修改不属于仓库变更。
