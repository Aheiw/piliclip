import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart' as api;
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/services/download/mp4_download_service.dart';
import 'package:PiliPlus/services/download/mp4_mux_arguments.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path_provider/path_provider.dart';

enum ClipState {
  waiting('等待中'),
  loading('解析中'),
  downloading('下载中'),
  muxing('封装中'),
  saving('保存中'),
  done('已保存'),
  skipped('已跳过'),
  failed('失败'),
  cancelled('已取消');

  const ClipState(this.label);
  final String label;
}

class ClipJob {
  ClipJob(
    this.title,
    this.options, {
    this.folder,
    this.source,
    this.item,
    this.load,
    this.folderId,
    this.order = FavOrderType.mtime,
  });
  final String title;
  final String? folder;
  final ClipOptions options;
  final ClipSource? source;
  final FavDetailItemModel? item;
  final Future<List<FavDetailItemModel>> Function(void Function(int))? load;
  final int? folderId;
  final FavOrderType order;
  ClipState state = ClipState.waiting;
  CancelToken token = CancelToken();
  String? uri;
  String message = '';
  double? progress;
  int? session;
  bool get pending => state.index <= ClipState.saving.index;
  bool get cancellable =>
      pending && state != ClipState.saving && !token.isCancelled;
  String get status =>
      '${options.audio ? options.audioFormat.label : 'MP4'} · ${state.label} $message';
  String? get cover => source?.cover ?? item?.cover;

  Map<String, dynamic> toJson() => {
    'title': title,
    'folder': folder,
    'folderId': folderId,
    'order': order.name,
    'audio': options.audio,
    'audioFormat': options.audioFormat.name,
    'quality': options.quality,
    'share': options.share,
    'allParts': options.allParts,
    'source': source?.toJson(),
    if (item != null)
      'item': {
        'id': item!.id,
        'type': item!.type,
        'title': item!.title,
        'cover': item!.cover,
        'bvid': item!.bvid,
        'attr': item!.attr,
      },
    'state': state.name,
    'uri': uri,
    'message': message,
  };

  factory ClipJob.fromJson(Map<String, dynamic> json) {
    final job =
        ClipJob(
            json['title'] as String,
            (
              audio: json['audio'] as bool,
              quality: json['quality'] as int,
              audioFormat: ClipAudioFormat.fromName(
                json['audioFormat'],
                fallback: json['state'] == ClipState.done.name
                    ? ClipAudioFormat.m4a
                    : ClipAudioFormat.mp3,
              ),
              share: json['share'] as bool,
              allParts: json['allParts'] as bool,
            ),
            folder: json['folder'] as String?,
            folderId: json['folderId'] as int?,
            order: FavOrderType.values.byName(json['order'] as String),
            source: json['source'] == null
                ? null
                : ClipSource.fromJson(
                    Map<String, dynamic>.from(json['source'] as Map),
                  ),
            item: json['item'] == null
                ? null
                : FavDetailItemModel.fromJson(
                    Map<String, dynamic>.from(json['item'] as Map),
                  ),
          )
          ..state = ClipState.values.byName(json['state'] as String)
          ..uri = json['uri'] as String?
          ..message = json['message'] as String? ?? '';
    if (job.pending) {
      job
        ..state = ClipState.failed
        ..message = '已中断，点击重试';
    }
    return job;
  }
}

class ClipQueue extends ChangeNotifier {
  static final instance = ClipQueue();
  static const _channel = MethodChannel('PiliNara');
  final jobs = <ClipJob>[];
  ClipJob? active;
  bool _restored = false;
  Timer? _saveTimer;

  void restore() {
    if (_restored) return;
    _restored = true;
    final saved = GStorage.localCache.get('clip.jobs', defaultValue: const []);
    if (saved is List) {
      for (final row in saved) {
        try {
          jobs.add(ClipJob.fromJson(Map<String, dynamic>.from(row as Map)));
        } catch (_) {
          debugPrint('PiliClip ignored an invalid download record');
        }
      }
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (_restored) {
      _saveTimer ??= Timer(const Duration(milliseconds: 300), () {
        _saveTimer = null;
        unawaited(
          GStorage.localCache.put(
            'clip.jobs',
            jobs.map((job) => job.toJson()).toList(),
          ),
        );
      });
    }
  }

  void add(ClipSource source, ClipOptions options) {
    jobs.add(ClipJob(source.title, options, source: source));
    _start();
  }

  void folder(
    int id,
    String name,
    FavOrderType order,
    ClipOptions options,
    List<FavDetailItemModel>? selected,
  ) {
    final dir = clipName(name);
    if (selected == null) {
      jobs.add(
        ClipJob(
          name,
          options,
          folder: dir,
          folderId: id,
          order: order,
          load: (progress) => loadFolder(id, order, progress),
        ),
      );
    } else {
      jobs.addAll(_items(selected, options, dir));
    }
    _start();
  }

  Iterable<ClipJob> _items(
    List<FavDetailItemModel> items,
    ClipOptions options,
    String dir,
  ) => items.map(
    (item) => ClipJob(item.title ?? '收藏视频', options, folder: dir, item: item),
  );

  void cancel(ClipJob job) {
    if (!job.cancellable) return;
    job.token.cancel();
    if (job.session case final id?) unawaited(FFmpegKit.cancel(id));
    if (job != active) job.state = ClipState.cancelled;
    notifyListeners();
  }

  void retry(ClipJob job) {
    if (job.pending || job.state == ClipState.done) return;
    job
      ..token = CancelToken()
      ..state = ClipState.waiting
      ..progress = null
      ..message = '';
    _start();
  }

  Future<int> deleteCompleted(Iterable<ClipJob> selection) async {
    final removed = <ClipJob>{};
    var failed = 0;
    for (final job in selection.toSet()) {
      if (job.state != ClipState.done || !jobs.contains(job)) continue;
      try {
        if (await _channel.invokeMethod<bool>('deleteClip', {'uri': job.uri}) ==
            true) {
          removed.add(job);
        } else {
          failed++;
        }
      } on PlatformException {
        failed++;
      } on MissingPluginException {
        failed++;
      }
    }
    if (removed.isNotEmpty) {
      jobs.removeWhere(removed.contains);
      notifyListeners();
      if (_restored) {
        _saveTimer?.cancel();
        _saveTimer = null;
        await GStorage.localCache.put(
          'clip.jobs',
          jobs.map((j) => j.toJson()).toList(),
        );
      }
    }
    return failed;
  }

  Future<void> share(ClipJob job) async {
    try {
      await _channel.invokeMethod<void>('shareClip', {'uri': job.uri});
    } catch (_) {
      SmartDialog.showToast('文件不存在或无法分享，请在下载目录中查看');
    }
  }

  Future<void> open(ClipJob job) async {
    try {
      await _channel.invokeMethod<void>('openClip', {'uri': job.uri});
    } catch (_) {
      SmartDialog.showToast('文件不存在或没有可打开此文件的应用');
    }
  }

  void _start() {
    notifyListeners();
    if (active == null) unawaited(_drain());
  }

  Future<void> _drain() async {
    while (true) {
      final index = jobs.indexWhere((j) => j.state == ClipState.waiting);
      if (index < 0) break;
      final job = jobs[index];
      active = job;
      job.state = ClipState.loading;
      notifyListeners();
      try {
        if (job.source != null) {
          await _export(job);
          job.state = ClipState.done;
          if (job.options.share &&
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed) {
            await share(job);
          }
        } else {
          final children = await _expand(job);
          _check(job);
          if (children.isEmpty) {
            job
              ..state = ClipState.skipped
              ..message = '无可下载内容';
          } else {
            // Completed jobs before this one may have been deleted during expansion.
            final position = jobs.indexOf(job);
            jobs.replaceRange(position, position + 1, children);
          }
        }
      } catch (e) {
        job.state = job.token.isCancelled
            ? ClipState.cancelled
            : e is api.Error
            ? ClipState.skipped
            : ClipState.failed;
        job.message = job.token.isCancelled
            ? ''
            : switch (e) {
                api.Error() => e.errMsg ?? '内容不可用',
                StateError() => e.message,
                PlatformException() || FileSystemException() => '请检查存储空间和权限',
                _ => '请检查网络后重试',
              };
      }
      job.progress = null;
      active = null;
      notifyListeners();
    }
    final failed = jobs
        .where(
          (j) => j.state == ClipState.failed || j.state == ClipState.skipped,
        )
        .length;
    SmartDialog.showToast(
      failed > 0 ? '队列已结束，$failed 项失败或跳过，可在离线缓存中重试' : '下载队列已结束',
    );
  }

  Future<List<ClipJob>> _expand(ClipJob job) async {
    final load =
        job.load ??
        (job.folderId == null
            ? null
            : (void Function(int) progress) =>
                  loadFolder(job.folderId!, job.order, progress));
    if (load != null) {
      final items = await load((page) {
        _check(job);
        job.message = '第 $page 页';
        notifyListeners();
      });
      return _items(items, job.options, job.folder!).toList();
    }
    final parts = await ClipSource.expand(job.item!, job.options.allParts);
    return [
      for (final part in parts)
        ClipJob(part.title, job.options, folder: job.folder, source: part),
    ];
  }

  void _check(ClipJob job) {
    if (job.token.isCancelled) throw const ClipCancelled();
  }

  Future<void> _export(ClipJob job) async {
    final streams = await job.source!.resolve(job.options);
    _check(job);
    final dir = await (await getTemporaryDirectory()).createTemp('piliclip-');
    try {
      final audio = job.options.audio;
      final suffix = audio ? job.options.audioFormat.name : 'mp4';
      final output = File('${dir.path}/out.$suffix');
      final first = File('${dir.path}/stream.m4s');
      final second = File('${dir.path}/sound.m4s');
      final separate = streams.audio != null && streams.video != null;
      job.state = ClipState.downloading;
      notifyListeners();
      final timer = Stopwatch()..start();
      var last = 0;
      var bytes = 0;
      var previous = 0;
      Future<void> download(String url, File file, int index) async {
        _check(job);
        await Mp4DownloadService.downloadStream(url, file, job.token, (
          n,
          total,
        ) {
          final now = timer.elapsedMilliseconds;
          if (now - last < 250 && n != total) return;
          job.progress = total > 0
              ? (index + n / total) / (separate ? 2 : 1)
              : null;
          if (now > last) {
            job.message =
                '${((bytes + n - previous) * 1000 / (now - last) / 1048576).toStringAsFixed(1)} MB/s';
          }
          last = now;
          previous = bytes + n;
          notifyListeners();
        });
        bytes += await file.length();
      }

      await download(streams.video ?? streams.audio!, first, 0);
      if (separate) await download(streams.audio!, second, 1);
      _check(job);
      job
        ..progress = null
        ..message = ''
        ..state = ClipState.muxing;
      notifyListeners();
      final args = audio
          ? Mp4MuxArguments.audio(
              first.path,
              output.path,
              format: job.options.audioFormat,
              quality: job.options.quality,
              transcode: streams.audio == null,
            )
          : Mp4MuxArguments.build(
              videoPath: first.path,
              audioPath: separate ? second.path : null,
              outputPath: output.path,
              isDash: separate,
            );
      final done = Completer<bool>();
      final session = await FFmpegKit.executeWithArgumentsAsync(args, (
        s,
      ) async {
        final code = await s.getReturnCode();
        done.complete(code != null && ReturnCode.isSuccess(code));
      });
      job.session = session.getSessionId();
      if (job.token.isCancelled) await FFmpegKit.cancel(job.session);
      final ok = await done.future;
      job.session = null;
      _check(job);
      if (!ok || !output.existsSync() || await output.length() == 0) {
        throw StateError('封装失败');
      }
      _check(job);
      job.state = ClipState.saving;
      notifyListeners();
      job.uri = await _channel.invokeMethod<String>('saveClip', {
        'source': output.path,
        'name': '${clipName(job.title)}.$suffix',
        'folder': job.folder,
      });
      if (job.uri == null || job.uri!.isEmpty) {
        throw StateError('文件已写入，但无法取得可访问的文件地址');
      }
    } finally {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        debugPrint('PiliClip temporary file cleanup failed');
      }
    }
  }
}

class ClipCancelled implements Exception {
  const ClipCancelled();
}
