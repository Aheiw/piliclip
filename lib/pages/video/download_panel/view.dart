import 'dart:io' show Platform;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/download/task_view.dart';
import 'package:PiliPlus/pages/video/download_panel/mode_controls.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class DownloadPanel extends StatefulWidget {
  const DownloadPanel({
    super.key,
    required this.index,
    this.pgcItem,
    this.videoDetail,
    required this.episodes,
    required this.videoDetailController,
    required this.heroTag,
    this.ugcIntroController,
    required this.cidSet,
    required this.onClose,
  });

  final int index;
  final PgcInfoModel? pgcItem;
  final VideoDetailData? videoDetail;
  final List<ugc.BaseEpisodeItem> episodes;
  final VideoDetailController videoDetailController;
  final String heroTag;
  final UgcIntroController? ugcIntroController;
  final Set<int> cidSet;
  final VoidCallback onClose;

  @override
  State<DownloadPanel> createState() => _DownloadPanelState();
}

class _DownloadPanelState extends State<DownloadPanel> {
  final DownloadService _downloadService = Get.find<DownloadService>();
  final ListController _listController = ListController();
  final ScrollController _scrollController = ScrollController();

  Set<int> get cidSet => _mode == SaveMode.cache
      ? widget.cidSet
      : {
          for (final job in ClipQueue.instance.jobs)
            if (job.source != null &&
                job.options.audio == (_mode == SaveMode.audio) &&
                (!job.options.audio || job.options.audioFormat == _audioFormat) &&
                (job.pending || job.state == ClipState.done))
              job.source!.cid,
        };
  SaveMode _mode = SaveMode.cache;
  bool _showTasks = false;
  late bool _share =
      GStorage.setting.get('clip.share', defaultValue: false) == true;
  VideoQuality _quality = VideoQuality.fromCode(Pref.defaultVideoQa);
  AudioQuality _audioQuality = AudioQuality.fromCode(Pref.defaultAudioQa);
  ClipAudioFormat _audioFormat = ClipAudioFormat.fromName(
    GStorage.setting.get('clip.audioFormat'),
  );

  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  /// 该条目所属的 UGC 合集，序号取它在 `episodes`（ugcSeason 各 section
  /// 拉平）中的位置，也就是合集里的原顺序。
  ///
  /// 只有合集成员才算：成员是 [ugc.EpisodeItem]；「有 ugcSeason 但 sections
  /// 为空、episodes 退化成单视频分P列表」时拿到的是 [Part]，此时不属于任何
  /// 合集，这些分P 仍按 avid 归成同一页。
  SeasonInfo? _seasonInfo(
    ugc.BaseEpisodeItem episode,
    ugc.EpisodeItem? parent,
  ) {
    final item = parent ?? episode;
    if (item is! ugc.EpisodeItem) {
      return null;
    }
    final index = widget.episodes.indexOf(item);
    return index < 0 ? null : widget.videoDetail?.seasonInfo(index);
  }

  @override
  void initState() {
    super.initState();
    if (widget.index != -1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _listController.jumpToItem(
          index: widget.index,
          scrollController: _scrollController,
          alignment: 0,
        );
      });
    }
  }

  @override
  void dispose() {
    _listController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = colorScheme.outline.withValues(alpha: 0.2);
    return Material(
      color: colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              if (_showTasks)
                IconButton(
                  tooltip: '返回缓存选择',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() => _showTasks = false),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _showTasks ? '离线缓存' : '缓存',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              if (!_showTasks)
                IconButton(
                  tooltip: '查看列表',
                  icon: const Icon(Icons.list_alt),
                  onPressed: () => setState(() => _showTasks = true),
                ),
              IconButton(
                tooltip: '关闭',
                icon: const Icon(Icons.close),
                onPressed: widget.onClose,
              ),
            ],
          ),
          if (_showTasks)
            const Expanded(child: DownloadTaskView())
          else ...[
            _buildHeader(),
            _buildBody(),
            Divider(height: 1, color: dividerColor),
            _buildFooter(dividerColor),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return DownloadModeControls(
      mode: _mode,
      allowFiles: Platform.isAndroid,
      onMode: (mode) async {
        if (mode != SaveMode.cache &&
            !await ImageUtils.checkPermissionDependOnSdkInt()) {
          return;
        }
        if (!mounted) return;
        setState(() {
          _mode = mode;
          if (mode == SaveMode.audio &&
              ![
                AudioQuality.k192,
                AudioQuality.k132,
                AudioQuality.k64,
              ].contains(_audioQuality)) {
            _audioQuality = AudioQuality.k192;
          }
        });
      },
      videoQuality: _quality,
      audioQuality: _audioQuality,
      onVideoQuality: (value) => setState(() => _quality = value),
      onAudioQuality: (value) => setState(() => _audioQuality = value),
      audioFormat: _audioFormat,
      onAudioFormat: (value) {
        setState(() => _audioFormat = value);
        GStorage.setting.put('clip.audioFormat', value.name);
      },
      share: _share,
      onShare: (value) {
        setState(() => _share = value);
        GStorage.setting.put('clip.share', value);
      },
      cacheControl: Builder(
        builder: (context) => iconButton(
          size: 34,
          iconSize: 20,
          tooltip: '缓存字幕/分段',
          onPressed: () {
            _downloadService.toggleCachePlayInfo();
            (context as Element).markNeedsBuild();
          },
          icon: Icon(
            _downloadService.cachePlayInfo
                ? Icons.subtitles_outlined
                : Icons.subtitles_off_outlined,
            color: _downloadService.cachePlayInfo
                ? colorScheme.onSurfaceVariant
                : colorScheme.outline,
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final episodes = widget.episodes;
    return Expanded(
      child: Material(
        type: MaterialType.transparency,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 100),
              sliver: SuperSliverList.builder(
                itemCount: episodes.length,
                listController: _listController,
                itemBuilder: (context, index) {
                  final episode = episodes[index];
                  if (episode is ugc.EpisodeItem &&
                      (episode.pages?.length ?? 0) > 1) {
                    return Builder(
                      builder: (itemContext) => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildItem(
                            index: index,
                            hasParts: true,
                            episode: episode,
                            isCurrentIndex: index == widget.index,
                            onPartsChanged: () {
                              if (itemContext.mounted) {
                                (itemContext as Element).markNeedsBuild();
                              } else if (mounted) {
                                setState(() {});
                              }
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            child: PagePanel(
                              parts: episode.pages,
                              cover: episode.arc?.pic,
                              ugcIntroController: widget.ugcIntroController!,
                              bvid: episode.bvid ?? IdUtils.av2bv(episode.aid!),
                              cidSet: cidSet,
                              onDownload: (part) {
                                final downloaded = _onDownload(
                                  indexInSeason: index,
                                  episode: part,
                                  parent: episode,
                                );
                                // File modes rebuild cidSet from the queue on each read.
                                if (downloaded && itemContext.mounted) {
                                  (itemContext as Element).markNeedsBuild();
                                }
                                return downloaded;
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return _buildItem(
                    index: index,
                    hasParts: false,
                    episode: episode,
                    isCurrentIndex: index == widget.index,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Iterable<Part> _remainingParts(ugc.EpisodeItem episode) {
    final selected = cidSet;
    return (episode.pages ?? const <Part>[]).where(
      (part) => part.cid != null && !selected.contains(part.cid),
    );
  }

  void _onDownloadAllParts({
    required int indexInSeason,
    required ugc.EpisodeItem episode,
    VoidCallback? onDownloaded,
  }) {
    final pages = episode.pages;
    if (pages == null || pages.isEmpty) return;
    final total = pages.length;
    final uncached = _remainingParts(episode).length;
    final action = _mode == SaveMode.cache ? '缓存' : '下载';
    if (uncached == 0) {
      SmartDialog.showToast('全部分P已$action');
      return;
    }
    final title = episode.title ?? '';
    final content = uncached == total
        ? '确定$action「$title」的全部 $total 个分P？'
        : '确定$action「$title」的剩余 $uncached 个分P？（共 $total 个分P）';
    showConfirmDialog(
      context: context,
      title: Text('$action全部分P'),
      content: Text(content),
      onConfirm: () {
        if (!mounted) return;
        if (_onDownload(
          indexInSeason: indexInSeason,
          episode: episode,
          isDownloadAll: true,
        )) {
          onDownloaded?.call();
        }
      },
    );
  }

  @pragma('vm:notify-debugger-on-exception')
  bool _onDownload({
    required int indexInSeason,
    required ugc.BaseEpisodeItem episode,
    bool isDownloadAll = false,
    ugc.EpisodeItem? parent,
  }) {
    // The parent CID can be missing or equal to an already selected first part.
    if (episode is ugc.EpisodeItem && (episode.pages?.length ?? 0) > 1) {
      if (!isDownloadAll) return false;
      var downloadedAny = false;
      for (final part in _remainingParts(episode)) {
        if (_onDownload(
          indexInSeason: indexInSeason,
          episode: part,
          parent: episode,
        )) {
          downloadedAny = true;
        }
      }
      return downloadedAny;
    }

    final cid = episode.cid;
    // on download
    if (cid == null) {
      SmartDialog.showToast('null cid');
      return false;
    }

    if (cidSet.contains(cid)) {
      if (kDebugMode) {
        SmartDialog.showToast('downloaded');
      }
      return false;
    }

    try {
      if (_mode != SaveMode.cache) {
        late final ClipSource source;
        switch (episode) {
          case Part part:
            final detail = widget.videoDetail;
            source = ClipSource(
              '${parent?.title ?? detail?.title ?? '视频'}'
              '${part.part == null ? '' : ' · ${part.part}'}',
              parent?.bvid ??
                  (parent?.aid == null
                      ? detail!.bvid!
                      : IdUtils.av2bv(parent!.aid!)),
              cid,
              cover: parent?.arc?.pic ?? detail?.pic,
            );
          case ugc.EpisodeItem item:
            source = ClipSource(
              item.title ?? '视频',
              item.bvid ?? IdUtils.av2bv(item.aid!),
              cid,
              cover: item.arc?.pic,
            );
          case pgc.EpisodeItem item:
            source = ClipSource(
              item.showTitle ?? item.title ?? '视频',
              item.bvid ?? '',
              cid,
              type: widget.videoDetailController.downloadVideoType,
              epId: item.epId ?? item.id,
              seasonId: widget.pgcItem?.seasonId,
              language: widget.videoDetailController.currLang.value,
              cover: item.cover,
            );
        }
        ClipQueue.instance.add(source, (
          audio: _mode == SaveMode.audio,
          quality: _mode == SaveMode.audio ? _audioQuality.code : _quality.code,
          audioFormat: _audioFormat,
          share: _share,
          allParts: true,
        ));
        return true;
      }
      final seasonInfo = _seasonInfo(episode, parent);
      switch (episode) {
        case Part part:
          _downloadService.downloadVideo(
            page: part,
            videoDetail: parent == null ? widget.videoDetail : null,
            videoArc: parent,
            videoQuality: _quality,
            audioQuality: _audioQuality,
            seasonInfo: seasonInfo,
          );
          break;
        case ugc.EpisodeItem episode:
          _downloadService.downloadVideo(
            page: episode.pages!.first,
            videoDetail: null,
            videoArc: episode,
            videoQuality: _quality,
            audioQuality: _audioQuality,
            seasonInfo: seasonInfo,
          );
          break;
        case pgc.EpisodeItem episode:
          _downloadService.downloadBangumi(
            index: indexInSeason,
            pgcItem: widget.pgcItem!,
            episode: episode,
            quality: _quality,
            audioQuality: _audioQuality,
          );
          break;
      }
      cidSet.add(cid);
      return true;
    } catch (e, s) {
      Utils.reportError(e, s);
      SmartDialog.showToast(e.toString());
    }
    return false;
  }

  Widget _buildItem({
    required int index,
    required bool hasParts,
    required bool isCurrentIndex,
    required ugc.BaseEpisodeItem episode,
    VoidCallback? onPartsChanged,
  }) {
    late String title;
    num? duration;
    int? pubdate;
    int? view;
    int? danmaku;
    bool? isCharging;
    int? cid;

    String? cover;
    bool? cacheWidth;

    switch (episode) {
      case Part part:
        cid = part.cid;
        cover = part.firstFrame ?? widget.videoDetail?.pic;
        title = part.part ?? widget.videoDetail!.title!;
        duration = part.duration;
        pubdate = part.ctime;
        cacheWidth = part.dimension?.cacheWidth;
        break;
      case ugc.EpisodeItem item:
        cid = item.cid;
        title = item.title!;
        if (item.arc case final arc?) {
          cover = arc.pic;
          duration = arc.duration;
          pubdate = arc.pubdate;
          if (arc.stat case final stat?) {
            view = stat.view;
            danmaku = stat.danmaku;
          }
          cacheWidth = arc.dimension?.cacheWidth;
        }
        if (item.attribute == 8) {
          isCharging = true;
        }
        break;
      case pgc.EpisodeItem item:
        cid = item.cid;
        title = item.showTitle ?? item.title!;
        cover = item.cover;
        if (item.from == 'pugv') {
          duration = item.duration;
          view = item.play;
        } else {
          duration = item.duration == null ? null : item.duration! ~/ 1000;
        }
        pubdate = item.pubTime;
        cacheWidth = item.dimension?.cacheWidth;
        break;
    }
    late final primary = colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SizedBox(
        height: 110,
        child: Builder(
          builder: (context) {
            return Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () {
                  if (hasParts && episode is ugc.EpisodeItem) {
                    _onDownloadAllParts(
                      indexInSeason: index,
                      episode: episode,
                      onDownloaded: onPartsChanged,
                    );
                    return;
                  }
                  if (_onDownload(
                    indexInSeason: index,
                    episode: episode,
                  )) {
                    (context as Element).markNeedsBuild();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Style.safeSpace,
                    vertical: 5,
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      if (cover?.isNotEmpty == true)
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            NetworkImgLayer(
                              src: cover,
                              width: 160,
                              height: 100,
                              cacheWidth: cacheWidth,
                            ),
                            if (duration != null && duration > 0)
                              PBadge(
                                text: DurationUtils.formatDuration(duration),
                                right: 6.0,
                                bottom: 6.0,
                                type: PBadgeType.gray,
                              ),
                            if (isCharging == true)
                              const PBadge(
                                text: '充电专属',
                                top: 6,
                                right: 6,
                                type: PBadgeType.error,
                              )
                            else if (episode.badge != null)
                              PBadge(
                                text: episode.badge,
                                top: 6,
                                right: 6,
                                type: episode.badgeType,
                              ),
                          ],
                        )
                      else if (isCurrentIndex)
                        Image.asset(
                          Assets.livingStatic,
                          color: primary,
                          height: 12,
                          cacheHeight: 12.cacheSize(context),
                          semanticLabel: '正在播放：',
                        ),
                      Expanded(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    textAlign: TextAlign.start,
                                    style: TextStyle(
                                      height: 1.42,
                                      letterSpacing: 0.3,
                                      fontWeight: isCurrentIndex
                                          ? FontWeight.bold
                                          : null,
                                      color: isCurrentIndex ? primary : null,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (pubdate != null)
                                  Text(
                                    DateFormatUtils.format(pubdate),
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1,
                                      color: colorScheme.outline,
                                      overflow: TextOverflow.clip,
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                Row(
                                  spacing: 8,
                                  children: [
                                    if (view != null)
                                      StatWidget(
                                        value: view,
                                        type: StatType.play,
                                      ),
                                    if (danmaku != null)
                                      StatWidget(
                                        value: danmaku,
                                        type: StatType.danmaku,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            if (hasParts && episode is ugc.EpisodeItem)
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: _remainingParts(episode).isNotEmpty
                                    ? Icon(
                                        size: 16,
                                        color: colorScheme.outline.withValues(
                                          alpha: 0.8,
                                        ),
                                        Icons.download_outlined,
                                      )
                                    : Icon(
                                        size: 13,
                                        color: colorScheme.secondary.withValues(
                                          alpha: 0.8,
                                        ),
                                        FontAwesomeIcons.circleDown,
                                      ),
                              )
                            else if (!hasParts && cidSet.contains(cid))
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Icon(
                                  size: 13,
                                  color: colorScheme.secondary.withValues(
                                    alpha: 0.8,
                                  ),
                                  FontAwesomeIcons.circleDown,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFooter(Color dividerColor) {
    return Ink(
      color: colorScheme.surfaceContainer,
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Row(
        children: [
          _buildBottomBtn(
            text: _mode == SaveMode.cache ? '缓存全部' : '下载全部',
            onTap: () {
              showConfirmDialog(
                context: context,
                title: Text(_mode == SaveMode.cache ? '确定缓存全部？' : '确定下载全部？'),
                onConfirm: () {
                  for (int i = 0; i < widget.episodes.length; i++) {
                    _onDownload(
                      indexInSeason: i,
                      episode: widget.episodes[i],
                      isDownloadAll: true,
                    );
                  }
                  if (mounted) setState(() {});
                },
              );
            },
          ),
          SizedBox(
            height: 20,
            child: VerticalDivider(
              width: 1,
              color: dividerColor,
            ),
          ),
          _buildBottomBtn(
            text: '查看列表',
            onTap: () => setState(() => _showTasks = true),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBtn({
    required String text,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 40,
          width: double.infinity,
          child: Center(
            child: Text(
              text,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
