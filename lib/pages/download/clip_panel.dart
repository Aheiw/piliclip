import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/pages/download/download/view.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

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
  final prefs = GStorage.setting;
  var audio = prefs.get('clip.audio', defaultValue: false) == true;
  var audioFormat = ClipAudioFormat.fromName(prefs.get('clip.audioFormat'));
  var videoQ = prefs.get('clip.videoQuality', defaultValue: 0) as int;
  var audioQ = prefs.get('clip.audioQuality', defaultValue: 0) as int;
  var allParts = true;
  final videos = {
    0: '最高可用',
    for (final q in VideoQuality.values) q.code: q.desc,
  };
  final audios = {
    0: '最高可用',
    for (final q in [AudioQuality.k192, AudioQuality.k132, AudioQuality.k64])
      q.code: q.desc,
  };
  if (!videos.containsKey(videoQ)) videoQ = 0;
  if (!audios.containsKey(audioQ)) audioQ = 0;
  final options = await showModalBottomSheet<ClipOptions>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '下载已选 $count 条',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('视频 MP4')),
                ButtonSegment(value: true, label: Text('音频')),
              ],
              selected: {audio},
              onSelectionChanged: (v) => update(() => audio = v.single),
            ),
            DropdownButton<int>(
              isExpanded: true,
              value: audio ? audioQ : videoQ,
              items: [
                for (final q in (audio ? audios : videos).entries)
                  DropdownMenuItem(value: q.key, child: Text(q.value)),
              ],
              onChanged: (q) => update(() {
                if (audio) {
                  audioQ = q!;
                } else {
                  videoQ = q!;
                }
              }),
            ),
            if (audio)
              DropdownButton<ClipAudioFormat>(
                isExpanded: true,
                value: audioFormat,
                items: [
                  for (final format in ClipAudioFormat.values)
                    DropdownMenuItem(
                      value: format,
                      child: Text('音频格式 ${format.label}'),
                    ),
                ],
                onChanged: (format) {
                  if (format != null) {
                    update(() => audioFormat = format);
                  }
                },
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(allParts ? '下载全部分 P' : '仅下载第一 P'),
              value: allParts,
              onChanged: (v) => update(() => allParts = v),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('开始下载'),
              onPressed: () => Navigator.pop<ClipOptions>(context, (
                audio: audio,
                quality: audio ? audioQ : videoQ,
                audioFormat: audioFormat,
                share: false,
                allParts: allParts,
              )),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(GetPageRoute(page: () => const DownloadPage())),
              child: const Text('查看缓存与下载'),
            ),
          ],
        ),
      ),
    ),
  );
  if (options == null || !await ImageUtils.checkPermissionDependOnSdkInt()) {
    return;
  }
  await prefs.putAll({
    'clip.audio': audio,
    'clip.audioFormat': audioFormat.name,
    if (audio) 'clip.audioQuality': audioQ else 'clip.videoQuality': videoQ,
  });
  ClipQueue.instance.folder(id, folder.title, order, options, items);
  if (selected && context.mounted) controller.handleSelect();
}
