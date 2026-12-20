import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/utils/video_utils.dart';

enum ClipAudioFormat {
  mp3('MP3'),
  m4a('M4A');

  const ClipAudioFormat(this.label);
  final String label;

  static ClipAudioFormat fromName(
    Object? value, {
    ClipAudioFormat fallback = mp3,
  }) => values.firstWhere(
    (format) => format.name == value,
    orElse: () => fallback,
  );
}

typedef ClipOptions = ({
  bool audio,
  int quality,
  ClipAudioFormat audioFormat,
  bool share,
  bool allParts,
});
typedef ClipStreams = ({String? video, String? audio});

String clipName(String title) {
  final safe = title
      .replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final name = String.fromCharCodes(safe.runes.take(58))
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  return name.isEmpty ? 'PiliClip' : name;
}

int? chooseQuality(Iterable<int> ids, int limit) {
  final available = ids.where((id) => limit == 0 || id <= limit).toList()
    ..sort();
  return available.lastOrNull;
}

Future<List<FavDetailItemModel>> collectFavorites(
  Future<FavDetailData> Function(int) fetch,
) async {
  final seen = <(int?, Object?)>{};
  final result = <FavDetailItemModel>[];
  for (var page = 1; ; page++) {
    final response = await fetch(page);
    final items = response.medias ?? const [];
    final before = result.length;
    for (final item in items) {
      if (seen.add((item.type, item.id ?? item.bvid))) result.add(item);
    }
    if (response.hasMore == false ||
        (response.hasMore == null && items.length < 20)) {
      break;
    }
    if (result.length == before) throw StateError('收藏夹分页异常');
  }
  return result;
}

Future<List<FavDetailItemModel>> loadFolder(
  int id,
  FavOrderType order,
  void Function(int) onPage,
) => collectFavorites((page) async {
  onPage(page);
  return (await FavHttp.userFavFolderDetail(
    mediaId: id,
    pn: page,
    ps: 20,
    order: order,
  )).data;
});

class ClipSource {
  const ClipSource(
    this.title,
    this.bvid,
    this.cid, {
    this.type = VideoType.ugc,
    this.epId,
    this.seasonId,
    this.language,
    this.cover,
  });
  final String title;
  final String bvid;
  final int cid;
  final VideoType type;
  final int? epId;
  final int? seasonId;
  final String? language;
  final String? cover;

  Map<String, dynamic> toJson() => {
    'title': title,
    'bvid': bvid,
    'cid': cid,
    'type': type.name,
    'epId': epId,
    'seasonId': seasonId,
    'language': language,
    'cover': cover,
  };

  factory ClipSource.fromJson(Map<String, dynamic> json) => ClipSource(
    json['title'] as String,
    json['bvid'] as String,
    json['cid'] as int,
    type: VideoType.values.byName(json['type'] as String),
    epId: json['epId'] as int?,
    seasonId: json['seasonId'] as int?,
    language: json['language'] as String?,
    cover: json['cover'] as String?,
  );

  static Future<List<ClipSource>> expand(
    FavDetailItemModel item,
    bool all,
  ) async {
    if (item.attr == 1 || item.attr == 9 || item.type == 12) return [];
    final title = item.title ?? item.bvid ?? 'PiliClip';
    if (item.type == 24) {
      if (item.id == null) return [];
      final info = (await SearchHttp.pgcInfo(epId: item.id)).data;
      final episode = [
        ...?info.episodes,
        for (final section in info.sections ?? []) ...?section.episodes,
      ].where((e) => e.id == item.id || e.epId == item.id).firstOrNull;
      if (episode?.cid == null) return [];
      return [
        ClipSource(
          title,
          episode!.bvid ?? item.bvid ?? '',
          episode.cid!,
          type: VideoType.pgc,
          epId: item.id,
          seasonId: info.seasonId,
          cover: item.cover,
        ),
      ];
    }
    final bv = item.bvid;
    if (bv == null || bv.isEmpty) return [];
    if (!all && item.ugc?.firstCid != null) {
      return [ClipSource(title, bv, item.ugc!.firstCid!, cover: item.cover)];
    }
    final info = (await VideoHttp.videoIntro(bvid: bv)).data;
    final pages = info.pages;
    if (pages == null || pages.isEmpty) {
      return info.cid == null
          ? []
          : [ClipSource(title, bv, info.cid!, cover: item.cover)];
    }
    return [
      for (final page in pages.take(all ? pages.length : 1))
        if (page.cid != null)
          ClipSource(
            pages.length == 1
                ? title
                : 'P${page.page ?? page.cid} $title ${page.part ?? ''}',
            bv,
            page.cid!,
            cover: item.cover,
          ),
    ];
  }

  Future<ClipStreams> resolve(ClipOptions options) async {
    final target = options.audio ? 16 : options.quality;
    final info = (await VideoHttp.videoUrl(
      bvid: bvid.isEmpty ? null : bvid,
      cid: cid,
      epid: epId,
      seasonId: seasonId,
      qn: target == 0 ? 127 : target,
      videoType: type,
      language: language,
      tryLook: false,
    )).data;
    final dash = info.dash;
    if (dash == null) {
      final files = info.durl;
      if (files == null ||
          files.length != 1 ||
          (!options.audio && target > 0 && (info.quality ?? 0) > target)) {
        throw StateError('无可用的单文件视频流');
      }
      return (video: VideoUtils.getCdnUrl(files.single.playUrls), audio: null);
    }
    final audio = compatibleAudio(dash);
    if (audio.isEmpty) throw StateError('没有可用的 AAC 音轨');
    final track = VideoUtils.findTargetAudio(
      audio,
      options.audio && options.quality > 0
          ? options.quality
          : AudioQuality.k192.code,
    );
    final sound = VideoUtils.getCdnUrl(track.playUrls, isAudio: true);
    if (options.audio) return (video: null, audio: sound);
    final videos = dash.video ?? <VideoItem>[];
    final quality = chooseQuality(videos.map((e) => e.id), target);
    if (quality == null) throw StateError('没有可用的画质');
    final candidates = videos.where((v) => v.id == quality);
    final video =
        candidates.where((v) => v.codecid == 7).firstOrNull ?? candidates.first;
    return (video: VideoUtils.getCdnUrl(video.playUrls), audio: sound);
  }
}

List<AudioItem> compatibleAudio(Dash dash) => [
  for (final a in dash.audio ?? <AudioItem>[])
    if (a.codecs?.startsWith('mp4a') == true ||
        (a.codecs == null && const [30216, 30232, 30280].contains(a.id)))
      a,
];
