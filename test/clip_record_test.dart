import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const options = (
    audio: true,
    quality: 30280,
    audioFormat: ClipAudioFormat.mp3,
    share: false,
    allParts: true,
  );
  test('completed files retain source, cover and URI after restart', () {
    final original =
        ClipJob(
            '音频',
            options,
            source: const ClipSource(
              '音频',
              'BV1',
              42,
              type: VideoType.pgc,
              epId: 4,
              seasonId: 5,
              language: 'zh',
              cover: 'cover',
            ),
            folder: '收藏夹',
          )
          ..state = ClipState.done
          ..uri = 'content://media/external/downloads/42';
    final restored = ClipJob.fromJson(original.toJson());
    expect(restored.state, ClipState.done);
    expect(restored.uri, original.uri);
    expect(restored.source!.toJson(), original.source!.toJson());
    expect(restored.options, options);
    expect(restored.folder, '收藏夹');
    expect(restored.status, contains('MP3'));
  });
  test('legacy audio jobs use the MP3 default output format', () {
    final original = ClipJob(
      '旧音频',
      options,
      source: const ClipSource('旧音频', 'BV1', 42),
    );
    final json = original.toJson()..remove('audioFormat');
    final restored = ClipJob.fromJson(json);
    expect(restored.options.audioFormat, ClipAudioFormat.mp3);
    expect(restored.status, contains('MP3'));
  });
  test('interrupted and cancelled jobs remain manually retryable', () {
    for (final status in ClipState.values.where((s) => s != ClipState.done)) {
      final original = ClipJob(
        '视频',
        options,
        source: const ClipSource('视频', 'BV1', 42),
      )..state = status;
      final restored = ClipJob.fromJson(original.toJson());
      expect(restored.pending, false);
      expect(restored.state, original.pending ? ClipState.failed : status);
      if (original.pending) expect(restored.message, contains('已中断'));
    }
  });
  test('unexpanded favorite jobs retain pagination and item identity', () {
    final folder = ClipJob(
      '整夹',
      options,
      folderId: 88,
      folder: '整夹',
      order: FavOrderType.pubtime,
    );
    final restored = ClipJob.fromJson(folder.toJson());
    expect(restored.folderId, 88);
    expect(restored.order, FavOrderType.pubtime);
    final item = ClipJob(
      '多P',
      options,
      folder: '整夹',
      item: FavDetailItemModel(id: 7, type: 2, bvid: 'BV7', cover: 'cover'),
    );
    final restoredItem = ClipJob.fromJson(item.toJson()).item!;
    expect(restoredItem.id, 7);
    expect(restoredItem.bvid, 'BV7');
    expect(restoredItem.cover, 'cover');
  });
}
