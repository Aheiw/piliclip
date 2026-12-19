import 'dart:io';

import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/services/download/mp4_download_service.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Future<void> downloadClip(
  BuildContext context,
  VideoDetailController player,
  String title,
) async {
  final url = player.videoUrl;
  if (url == null || url.isEmpty || player.isQuerying) {
    SmartDialog.showToast('视频流尚未准备好');
    return;
  }
  final info = player.data;
  if (!Platform.isAndroid) {
    return Mp4DownloadService.downloadAndShare(
      context: context,
      title: title,
      videoUrl: url,
      audioUrl: player.audioUrl,
      isDash: info.dash != null,
    );
  }
  final source = ClipSource(
    title,
    player.bvid,
    player.cid.value,
    type: player.downloadVideoType,
    epId: player.epId,
    seasonId: player.seasonId,
    language: player.currLang.value,
  );
  final options = await _options(
    context,
    title,
    info: info,
    current: player.currentVideoQa.value?.code,
  );
  if (options != null) ClipQueue.instance.add(source, options);
}

Future<void> downloadFolder(
  BuildContext context,
  FavDetailController controller, {
  bool selected = false,
}) async {
  final folder = controller.folderInfo.value;
  final items = selected ? controller.allChecked.toList() : null;
  final count = items?.length ?? folder.mediaCount;
  if (count == 0) return;
  final id = controller.mediaId;
  final order = controller.order.value;
  final options = await _options(
    context,
    selected ? '下载已选 $count 条' : '下载全部 $count 条',
  );
  if (options == null) return;
  ClipQueue.instance.folder(id, folder.title, order, options, items);
  if (selected && context.mounted) controller.handleSelect();
}

Future<ClipOptions?> _options(
  BuildContext context,
  String title, {
  PlayUrlModel? info,
  int? current,
}) async {
  final batch = info == null;
  final prefs = GStorage.setting;
  final videos = <int, String>{
    0: '最高可用',
    if (batch)
      for (final q in VideoQuality.values) q.code: q.desc
    else if (info.dash != null)
      for (final v in info.dash!.video ?? <VideoItem>[]) v.id: v.quality.desc
    else if (info.quality != null)
      info.quality!: VideoQuality.fromCode(info.quality!).desc,
  };
  final audios = <int, String>{
    0: '最高可用',
    if (batch)
      for (final q in [AudioQuality.k192, AudioQuality.k132, AudioQuality.k64])
        q.code: q.desc
    else if (info.dash != null)
      for (final a in compatibleAudio(info.dash!)) a.id: a.quality,
  };
  bool audio = prefs.get('clip.audio', defaultValue: false) == true;
  bool share = !batch && prefs.get('clip.share', defaultValue: false) == true;
  bool allParts = true;
  int videoQ = prefs.get('clip.videoQuality', defaultValue: current ?? 0);
  int audioQ = prefs.get('clip.audioQuality', defaultValue: 0);
  if (!videos.containsKey(videoQ)) {
    videoQ = videos.containsKey(current) ? current! : 0;
  }
  if (!audios.containsKey(audioQ)) audioQ = 0;
  final queue = ClipQueue.instance..setPanel(true);
  ClipOptions? result;
  try {
    result = await showModalBottomSheet<ClipOptions>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final quality = audio ? audios : videos;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('视频 MP4')),
                      ButtonSegment(value: true, label: Text('音频 M4A')),
                    ],
                    selected: {audio},
                    onSelectionChanged: (s) => update(() => audio = s.single),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(audio ? '音质' : '画质'),
                      const SizedBox(width: 24),
                      Expanded(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: audio ? audioQ : videoQ,
                          items: [
                            for (final q in quality.entries)
                              DropdownMenuItem(
                                value: q.key,
                                child: Text(q.value),
                              ),
                          ],
                          onChanged: (q) => update(() {
                            if (audio) {
                              audioQ = q!;
                            } else {
                              videoQ = q!;
                            }
                          }),
                        ),
                      ),
                    ],
                  ),
                  if (batch)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(allParts ? '下载全部分 P' : '仅下载第一 P'),
                      value: allParts,
                      onChanged: (v) => update(() => allParts = v),
                    )
                  else
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('下载完成后自动打开分享'),
                      value: share,
                      onChanged: (v) => update(() => share = v),
                    ),
                  FilledButton.icon(
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('开始下载'),
                    onPressed: () => Navigator.pop<ClipOptions>(context, (
                      audio: audio,
                      quality: audio ? audioQ : videoQ,
                      share: share,
                      allParts: allParts,
                    )),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    queue.setPanel(false);
  }
  if (result == null || !await ImageUtils.checkPermissionDependOnSdkInt()) {
    return null;
  }
  await prefs.putAll({
    'clip.audio': audio,
    if (!batch) 'clip.share': share,
    if (audio) 'clip.audioQuality': audioQ else 'clip.videoQuality': videoQ,
  });
  return result;
}

Future<void> showClipQueue() async {
  final queue = ClipQueue.instance;
  if (queue.panelOpen) return;
  queue.setPanel(true);
  try {
    await showModalBottomSheet<void>(
      context: Get.overlayContext!,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .7,
          child: ListenableBuilder(
            listenable: queue,
            builder: (context, _) => Column(
              children: [
                ListTile(
                  title: const Text('文件下载'),
                  subtitle: const Text('Download/PiliClip'),
                  trailing: queue.active == null
                      ? null
                      : TextButton(
                          onPressed: () {
                            for (final j in queue.jobs) {
                              if (j.cancellable) queue.cancel(j);
                            }
                          },
                          child: const Text('取消全部'),
                        ),
                ),
                Expanded(
                  child: queue.jobs.isEmpty
                      ? const Center(child: Text('暂无下载任务'))
                      : ListView.builder(
                          itemCount: queue.jobs.length,
                          itemBuilder: (context, i) {
                            final job = queue.jobs[i];
                            return ListTile(
                              title: Text(
                                job.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    job.status,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (job == queue.active)
                                    LinearProgressIndicator(
                                      value: job.progress,
                                    ),
                                ],
                              ),
                              trailing: job.cancellable
                                  ? IconButton(
                                      tooltip: '取消',
                                      icon: const Icon(Icons.close),
                                      onPressed: () => queue.cancel(job),
                                    )
                                  : job.state == ClipState.done
                                  ? IconButton(
                                      tooltip: '分享',
                                      icon: const Icon(Icons.share_outlined),
                                      onPressed: () => queue.share(job),
                                    )
                                  : job.pending
                                  ? null
                                  : IconButton(
                                      tooltip: '重试',
                                      icon: const Icon(Icons.refresh),
                                      onPressed: () => queue.retry(job),
                                    ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  } finally {
    queue.setPanel(false);
  }
}

class ClipBar extends StatelessWidget {
  const ClipBar({super.key});
  static final fullscreen = ValueNotifier(false);
  @override
  Widget build(BuildContext context) => Overlay(
    initialEntries: [OverlayEntry(builder: _buildBar)],
  );

  Widget _buildBar(BuildContext context) {
    final queue = ClipQueue.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([queue, fullscreen]),
      builder: (context, _) {
        final job = queue.active;
        if (job == null ||
            queue.panelOpen ||
            fullscreen.value ||
            MediaQuery.viewInsetsOf(context).bottom > 0) {
          return const SizedBox.shrink();
        }
        return SafeArea(
          child: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 64),
              child: Material(
                elevation: 5,
                borderRadius: BorderRadius.circular(12),
                color: ColorScheme.of(context).surfaceContainerHigh,
                child: queue.collapsed
                    ? IconButton(
                        onPressed: queue.toggle,
                        tooltip: '展开下载栏',
                        icon: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: job.progress,
                              strokeWidth: 2,
                            ),
                            const Icon(Icons.download, size: 18),
                          ],
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: ListTile(
                              onTap: showClipQueue,
                              title: Text(
                                job.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${job.status} · 剩余 ${queue.jobs.where((j) => j.pending).length}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  LinearProgressIndicator(value: job.progress),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '取消当前下载',
                            onPressed: job.cancellable
                                ? () => queue.cancel(job)
                                : null,
                            icon: const Icon(Icons.close),
                          ),
                          IconButton(
                            tooltip: '收起',
                            onPressed: queue.toggle,
                            icon: const Icon(Icons.keyboard_arrow_down),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
