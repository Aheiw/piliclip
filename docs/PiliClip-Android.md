# PiliClip 项目协作规范

先核对 `Aheiw/piliclip` 远端提交与 `pubspec.yaml`，保留统一任务页。不要用旧项目目录打包。

## 同步上游

本仓库最初按源码快照导入，与 PiliNara 不共享 Git 历史。本次以 `8bbec15b21d1` 为共同源码基线，已合入 [PiliNara 2.2.2](https://github.com/Starfallan/PiliNara/commit/661ebe469622f7719872b1a0b9b21155d0b3ac4c)。下次同步从这里开始，只应用上游增量：

```powershell
# 仅首次克隆尚未配置 upstream 时执行下一行
git remote add upstream https://github.com/Starfallan/PiliNara.git
git fetch --no-tags upstream main
git switch -c sync/pilinara-next origin/main
$previous = '661ebe469622f7719872b1a0b9b21155d0b3ac4c'
$next = git rev-parse upstream/main  # 或手动指定已核对的上游正式版提交
git diff --binary --full-index --output=.git/pilinara-update.diff $previous $next
git apply --3way --index .git/pilinara-update.diff
```

同步前先更新 `origin/main` 并确认工作区干净。解决冲突时保留 PiliClip 的包名、更新源、字幕列表、下载模式与队列、FFmpeg 依赖和分架构构建。核对新版本的 SDK 和锁文件，更新上面的 `$previous`，在 PR 中检查测试和构建结果后再合并。

## 项目基础

- 使用 Flutter 3.50.2、随 SDK 提供的 Dart 3.14 或更高版本，以及 JDK 21。
- 同步上游时，保持 `.fvmrc` 与 `pubspec.yaml` 的 Flutter 版本一致，并核对 `.github/workflows/piliclip-android.yml` 中的 `FLUTTER_REVISION`。

## GitHub 构建

优先使用 GitHub Actions 的 **Android** 工作流（`.github/workflows/android.yml`）。手动运行时留空 `tag` 可只构建并检查 APK，不发布 Release。`PiliClip Android` 是单独的 ARM64 调试工作流，不用于正式发布。

## 本地 Android 构建

Windows 本地构建前，先准备好项目专用的 Flutter SDK，并在该 SDK 上应用 `lib/scripts/patch.ps1` 中 Android 所需的框架补丁。更换 SDK 版本后需重新准备补丁。CI 脚本会重置 SDK 工作树，不要在共用 SDK 上直接运行。

确认当前终端使用 JDK 21 和对应的 Android SDK，然后运行仓库脚本：

```powershell
.\scripts\build_android_release.ps1 -Arm64
```

脚本会自动完成以下工作：

1. 依次查找 `-FlutterCommand` 指定的启动器、`FLUTTER_ROOT` 中的 SDK 或 `PATH` 上的 Flutter，按 `.fvmrc` 校验版本。
2. 沿用当前终端或启动器的 `PUB_CACHE`、`GRADLE_USER_HOME`、用户目录和临时目录设置。
3. 执行 `flutter pub get`。
4. 按 `.dart_tool/package_config.json` 定位 `material_ui`，排除 iOS 专用补丁。
5. 指定 `-Arm64` 时仅构建 Android arm64-v8a。
6. 输出生成的 APK 绝对路径。

不要直接执行 `flutter build apk`。这个项目依赖 Flutter SDK 和 `material_ui` 的本地补丁，直接构建会出现旧 API 不兼容错误。

例如，使用已准备好补丁的 FVM 项目 SDK：

```powershell
.\scripts\build_android_release.ps1 -Arm64 -FlutterCommand .\.fvm\flutter_sdk\bin\flutter.bat
```

## 修改代码前后的检查

- 修改下载逻辑后，确认音频下载最终生成 `.mp3`，并检查 FFmpeg 返回码和输出文件大小。
- 离线缓存完成列表必须支持单选、多选、长按进入选择和批量删除。
- 页面文案统一使用“离线缓存”，不要恢复为旧的“缓存与下载”文案。
- 修改 Dart 后运行针对性测试和 `flutter analyze`。
- CDN 换源测试运行 `flutter test test/video_utils_test.dart test/utils/cdn_url_test.dart`。
- 下载测试运行 `flutter test test/download_panel_test.dart test/clip_record_test.dart test/clip_download_test.dart`。真机验收检查我的页入口、已完成音频多选删除以及实际文件编码。
- 提交前运行 `git diff --check`。
- 不要把 Pub 缓存目录、构建产物、签名文件或本机路径配置提交到 Git。

## 变更范围

- 保持现有页面结构、状态管理和本地命名风格。
- 不要用 `git reset --hard`、`git checkout --` 或其他方式覆盖用户已有改动。
- 只修改完成任务所需的文件，构建时对 Pub 缓存的修改不属于仓库变更。
