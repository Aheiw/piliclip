import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/ugc.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/services/download/mp4_mux_arguments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MP3 is the default and the saved M4A choice is restored', () {
    expect(ClipAudioFormat.fromName(null), ClipAudioFormat.mp3);
    expect(ClipAudioFormat.fromName('m4a'), ClipAudioFormat.m4a);
  });
  test('fetches all six pages and drops repeated favorites', () async {
    final items = await collectFavorites(
      (page) async => FavDetailData(
        medias: List.generate(
          page == 6 ? 8 : 20,
          (i) => FavDetailItemModel(id: (page - 1) * 19 + i, type: 2),
        ),
        hasMore: page < 6,
      ),
    );
    expect(items.map((i) => i.id), orderedEquals(List.generate(103, (i) => i)));
  });
  test('stops on a repeated page and propagates errors', () async {
    await expectLater(
      collectFavorites(
        (page) async =>
            FavDetailData(medias: [FavDetailItemModel(id: 1)], hasMore: true),
      ),
      throwsStateError,
    );
  });
  test('skips deleted items and uses first CID for first-part mode', () async {
    final item = FavDetailItemModel(
      attr: 9,
      bvid: 'BV1',
      ugc: Ugc(firstCid: 42),
    );
    expect(await ClipSource.expand(item, true), isEmpty);
    item.attr = 0;
    expect((await ClipSource.expand(item, false)).single.cid, 42);
  });
  test('quality ceiling and highest available', () {
    expect(chooseQuality([80, 120, 64], 116), 80);
    expect(chooseQuality([80, 120, 64], 0), 120);
    expect(chooseQuality([80], 64), isNull);
  });
  test('sanitizes folder names and limits file name length', () {
    expect(clipName('..'), 'PiliClip');
    expect(clipName('a/b:c'), 'a_b_c');
    expect(clipName('片' * 100).length, 58);
  });
  test('M4A maps only audio and copies AAC', () {
    expect(
      Mp4MuxArguments.audio('a.m4s', 'a.m4a', format: ClipAudioFormat.m4a),
      containsAllInOrder([
        '-map',
        '0:a:0',
        '-vn',
        '-c:a',
        'copy',
        '-f',
        'ipod',
        'a.m4a',
      ]),
    );
  });
  test('MP3 transcodes AAC with the selected compatible bitrate', () {
    final args = Mp4MuxArguments.audio(
      'a.m4s',
      'a.mp3',
      format: ClipAudioFormat.mp3,
      quality: 30232,
    );
    expect(
      args,
      containsAllInOrder([
        '-map',
        '0:a:0',
        '-vn',
        '-c:a',
        'libmp3lame',
        '-b:a',
        '128k',
        '-f',
        'mp3',
        'a.mp3',
      ]),
    );
    expect(args, isNot(contains('copy')));
  });
  test('MP3 quality selection maps lower and highest source qualities', () {
    expect(
      Mp4MuxArguments.audio(
        'a.m4s',
        'a.mp3',
        format: ClipAudioFormat.mp3,
        quality: 30216,
      ),
      containsAllInOrder(['-b:a', '64k']),
    );
    expect(
      Mp4MuxArguments.audio('a.m4s', 'a.mp3'),
      containsAllInOrder(['-b:a', '192k']),
    );
  });
}
