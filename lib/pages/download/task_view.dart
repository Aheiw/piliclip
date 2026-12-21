import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/download/detail/widgets/item.dart';
import 'package:PiliPlus/pages/download/utils/cache_delete_confirm.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum DownloadKind {
  all('全部'),
  cache('普通缓存'),
  video('视频'),
  audio('音频');

  const DownloadKind(this.label);
  final String label;
}

class DownloadTaskView extends StatefulWidget {
  const DownloadTaskView({super.key});
  @override
  State<DownloadTaskView> createState() => _DownloadTaskViewState();
}

class _DownloadTaskViewState extends State<DownloadTaskView>
    implements MultiSelectBase<BiliDownloadEntryInfo> {
  final _service = Get.find<DownloadService>();
  final _queue = ClipQueue.instance;
  final _selected = Set<Object>.identity();
  bool _deleting = false;
  bool _completed = false;
  DownloadKind _kind = DownloadKind.all;
  @override
  final enableMultiSelect = false.obs;
  @override
  int get checkedCount => _selected.length;

  bool _matches(ClipJob job) =>
      (job.state == ClipState.done) == _completed &&
      (_kind == DownloadKind.all ||
          _kind == DownloadKind.audio && job.options.audio ||
          _kind == DownloadKind.video && !job.options.audio);

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {
    if (_deleting) return;
    setState(() {
      _selected.clear();
      enableMultiSelect.value = checked || !disableSelect;
      if (checked && _completed) {
        if (_kind == DownloadKind.all || _kind == DownloadKind.cache) {
          _selected.addAll(_service.downloadList.where((e) => e.isCompleted));
        }
        _selected.addAll(_queue.jobs.where(_matches));
      }
    });
  }

  @override
  void onSelect(BiliDownloadEntryInfo item) => _toggle(item);

  void _toggle(Object item) {
    if (!_completed || _deleting) return;
    setState(() {
      enableMultiSelect.value = true;
      if (!_selected.add(item)) _selected.remove(item);
    });
  }

  @override
  Future<void> onRemove() async {
    if (_deleting || _selected.isEmpty) return;
    final files = _selected.whereType<ClipJob>().toList();
    final caches = _selected.whereType<BiliDownloadEntryInfo>().toList();
    if (!await showConfirmDialog(
          context: context,
          title: Text('删除选中的 $checkedCount 项？'),
          content: const Text('将同时删除本地文件和记录，删除后无法恢复。'),
        ) ||
        !mounted) {
      return;
    }
    setState(() => _deleting = true);
    try {
      final failed = await _queue.deleteCompleted(files);
      if (caches.isNotEmpty) {
        await deleteLocalEntries(downloadService: _service, entries: caches);
      }
      if (failed > 0) SmartDialog.showToast('$failed 项删除失败，已保留记录');
    } catch (_) {
      SmartDialog.showToast('部分内容删除失败，请检查离线缓存');
    } finally {
      _deleting = false;
      if (mounted) handleSelect();
    }
  }

  @override
  void initState() {
    super.initState();
    _service.flagNotifier.add(_refresh);
    _service.waitForInitialization.then((_) => _refresh());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service.flagNotifier.remove(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selecting = enableMultiSelect.value;
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && selecting) handleSelect();
      },
      child: Column(
        children: [
          SizedBox(
            height: 46,
            child: Row(
              children: [
                if (selecting) ...[
                  IconButton(
                    tooltip: '取消',
                    onPressed: _deleting ? null : handleSelect,
                    icon: const Icon(Icons.close),
                  ),
                  Expanded(child: Text('已选 $checkedCount', maxLines: 1)),
                  TextButton(
                    onPressed: _deleting
                        ? null
                        : () => handleSelect(checked: true),
                    child: const Text('全选'),
                  ),
                  TextButton(
                    onPressed: _deleting || checkedCount == 0 ? null : onRemove,
                    style: TextButton.styleFrom(
                      foregroundColor: ColorScheme.of(context).error,
                    ),
                    child: const Text('删除'),
                  ),
                ] else ...[
                  for (final complete in [false, true])
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _completed = complete),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 2,
                                color: _completed == complete
                                    ? ColorScheme.of(context).primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: Text(
                            complete ? '已完成' : '进行中',
                            style: TextStyle(
                              color: _completed == complete
                                  ? ColorScheme.of(context).primary
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_completed)
                    TextButton(
                      onPressed: () => handleSelect(disableSelect: false),
                      child: const Text('多选'),
                    ),
                ],
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              children: [
                for (final kind in DownloadKind.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(kind.label),
                      selected: _kind == kind,
                      onSelected: _deleting
                          ? null
                          : (_) {
                              if (_kind == kind) return;
                              handleSelect();
                              setState(() => _kind = kind);
                            },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _queue,
              builder: (context, _) => Obx(() {
                final waiting = _service.waitDownloadQueue.toList();
                final current = _service.curDownload.value;
                final caches =
                    _kind == DownloadKind.all || _kind == DownloadKind.cache
                    ? (_completed ? _service.downloadList.toList() : waiting)
                    : <BiliDownloadEntryInfo>[];
                final files = _queue.jobs.where(_matches).toList();
                if (caches.isEmpty && files.isEmpty) {
                  return Center(
                    child: Text(_completed ? '暂无已完成内容' : '暂无进行中的任务'),
                  );
                }
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = (constraints.maxWidth / 520).floor().clamp(
                      1,
                      6,
                    );
                    return GridView.builder(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewPaddingOf(context).bottom + 12,
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: 124,
                      ),
                      itemCount: caches.length + files.length,
                      itemBuilder: (context, index) {
                        if (index >= caches.length) {
                          final job = files[index - caches.length];
                          return ClipTaskItem(
                            job: job,
                            selecting: selecting,
                            checked: _selected.contains(job),
                            toggle: () => _toggle(job),
                          );
                        }
                        final entry = caches[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(left: 12),
                              child: Text(
                                '普通缓存',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Stack(
                                children: [
                                  DetailItem(
                                    entry: entry,
                                    downloadService: _service,
                                    showTitle: true,
                                    isCurr: entry.cid == current?.cid,
                                    controller: this,
                                    checked: _selected.contains(entry),
                                    customOnLongPress:
                                        _completed && entry.isCompleted
                                        ? () => _toggle(entry)
                                        : null,
                                    showMoreButton: !selecting,
                                    onDelete: () {
                                      if (entry.isCompleted) {
                                        deleteLocalEntries(
                                          downloadService: _service,
                                          entries: [entry],
                                        );
                                      } else {
                                        _service.deleteDownload(
                                          entry: entry,
                                          removeQueue: true,
                                          downloadNext:
                                              entry.cid == current?.cid &&
                                              entry.status ==
                                                  DownloadStatus.downloading,
                                        );
                                      }
                                    },
                                  ),
                                  if (!entry.isCompleted)
                                    Positioned(
                                      right: 0,
                                      top: 0,
                                      child: IconButton(
                                        tooltip: '取消缓存',
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () =>
                                            _service.deleteDownload(
                                              entry: entry,
                                              removeQueue: true,
                                              downloadNext:
                                                  entry.cid == current?.cid &&
                                                  entry.status ==
                                                      DownloadStatus
                                                          .downloading,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class ClipTaskItem extends StatelessWidget {
  const ClipTaskItem({
    super.key,
    required this.job,
    required this.selecting,
    required this.checked,
    required this.toggle,
  });
  final ClipJob job;
  final bool selecting;
  final bool checked;
  final VoidCallback toggle;
  @override
  Widget build(BuildContext context) {
    final queue = ClipQueue.instance;
    final audio = job.options.audio;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: job.state == ClipState.done
            ? (selecting ? toggle : () => queue.open(job))
            : null,
        onLongPress: job.state == ClipState.done && !selecting ? toggle : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            spacing: 10,
            children: [
              SizedBox(
                width: 112,
                height: 70,
                child: job.cover?.isNotEmpty == true
                    ? NetworkImgLayer(src: job.cover, width: 112, height: 70)
                    : ColoredBox(
                        color: ColorScheme.of(context).surfaceContainer,
                        child: Icon(
                          audio
                              ? Icons.music_note_outlined
                              : Icons.video_file_outlined,
                        ),
                      ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      job.status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: ColorScheme.of(context).onSurfaceVariant,
                      ),
                    ),
                    if (job.options.quality > 0)
                      Text(
                        audio
                            ? AudioQuality.fromCode(job.options.quality).desc
                            : VideoQuality.fromCode(job.options.quality).desc,
                        style: const TextStyle(fontSize: 11),
                      ),
                    if (job.pending)
                      LinearProgressIndicator(
                        value: job.state == ClipState.waiting
                            ? 0
                            : job.progress,
                      ),
                  ],
                ),
              ),
              if (selecting)
                Checkbox(value: checked, onChanged: (_) => toggle())
              else if (job.cancellable)
                IconButton(
                  tooltip: '取消下载',
                  icon: const Icon(Icons.close),
                  onPressed: () => queue.cancel(job),
                )
              else if (job.state == ClipState.done)
                IconButton(
                  tooltip: '分享',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => queue.share(job),
                )
              else if (!job.pending)
                IconButton(
                  tooltip: '重试',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => queue.retry(job),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
