import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/download/task_view.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/download_panel/mode_controls.dart';
import 'package:PiliPlus/pages/video/download_panel/view.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Player extends Fake implements VideoDetailController {}

class _Intro extends Fake implements UgcIntroController {
  @override
  final indexNotifier = ValueNotifier(null);
}

class _Downloads extends DownloadService {
  final requested = <int>[];

  // Avoid starting filesystem downloads in a widget test.
  @override
  // ignore: must_call_super
  void onInit() {
    waitForInitialization = Future<void>.value();
  }

  @override
  void downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    AudioQuality? audioQuality,
    SeasonInfo? seasonInfo,
  }) {
    requested.add(page.cid!);
  }
}

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory('.dart_tool').createTemp('download-ui-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });
  tearDown(() {
    ClipQueue.instance.jobs.clear();
    Get.reset();
  });

  for (final size in [
    const Size(320, 640),
    const Size(1200, 800),
    const Size(1600, 900),
  ]) {
    testWidgets('cache panel stays outside the player at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Get.put<DownloadService>(_Downloads());
      final host = GlobalKey<MiniScaffoldState>();
      final frame = GlobalKey();
      var taps = 0;
      final player = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps++,
        child: const SizedBox.expand(child: ColoredBox(color: Colors.black)),
      );
      Widget pane() => MiniScaffold(
        key: host,
        body: const Center(child: Text('评论')),
      );
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: frame,
              child: size.width > size.height
                  ? Row(
                      children: [
                        SizedBox(width: size.width * .6, child: player),
                        Expanded(child: pane()),
                      ],
                    )
                  : Column(
                      children: [
                        SizedBox(height: 180, child: player),
                        Expanded(child: pane()),
                      ],
                    ),
            ),
          ),
        ),
      );
      final sheet = host.currentState!.showBottomSheet(
        constraints: const BoxConstraints(),
        (_) => DownloadPanel(
          index: -1,
          episodes: [Part(cid: 42, page: 1, part: '测试视频')],
          videoDetail: VideoDetailData(bvid: 'BV1', title: '测试视频'),
          videoDetailController: _Player(),
          heroTag: 'test',
          cidSet: const {},
          onClose: () => host.currentState!.closeBottomSheet(),
        ),
      );
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byType(DownloadPanel));
      if (size.width > size.height) {
        expect(panel.left, greaterThanOrEqualTo(size.width * .6));
        expect(panel.width, lessThanOrEqualTo(size.width * .4));
      } else {
        expect(panel.top, greaterThanOrEqualTo(180));
      }
      expect(panel.bottom, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(50, 80));
      expect(taps, 1);
      await tester.tap(find.text('查看列表'));
      await tester.pumpAndSettle();
      expect(find.byType(DownloadTaskView), findsOneWidget);
      expect(find.text('进行中'), findsOneWidget);
      expect(find.text('已完成'), findsOneWidget);
      await tester.tap(find.byTooltip('返回缓存选择'));
      await tester.pumpAndSettle();
      final controls = tester.widget<DownloadModeControls>(
        find.byType(DownloadModeControls),
      );
      expect(controls.mode, SaveMode.cache);
      await tester.runAsync(() async {
        final boundary =
            frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build').create();
        await File('build/download-panel-${size.width.toInt()}.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      sheet.close();
      await tester.pumpAndSettle();
      expect(find.byType(DownloadPanel), findsNothing);
      await tester.tapAt(const Offset(50, 80));
      expect(taps, 2);
    });
  }

  testWidgets('a season card confirms only its remaining parts', (tester) async {
    final downloads = _Downloads();
    Get.put<DownloadService>(downloads);
    final intro = _Intro();
    addTearDown(intro.indexNotifier.dispose);
    final cached = {41};
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: DownloadPanel(
            index: -1,
            episodes: [
              ugc.EpisodeItem(
                title: '多分P视频',
                bvid: 'BV1',
                pages: [
                  Part(cid: 41, page: 1, part: '第一部分'),
                  Part(cid: 42, page: 2, part: '第二部分'),
                  Part(cid: 43, page: 3, part: '第三部分'),
                ],
              ),
            ],
            videoDetailController: _Player(),
            ugcIntroController: intro,
            heroTag: 'test',
            cidSet: cached,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('多分P视频');
    expect(find.textContaining('剩余 2 个分P'), findsOneWidget);
    await tap('取消');
    expect(downloads.requested, isEmpty);
    expect(cached, {41});
    await tap('多分P视频');
    await tap('确认');
    expect(downloads.requested, [42, 43]);
    expect(cached, {41, 42, 43});
    expect(find.byIcon(Icons.download_outlined), findsNothing);
  });

  testWidgets('three modes fit a narrow panel and audio hides video quality', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var mode = SaveMode.cache;
    var share = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, update) => DownloadModeControls(
              mode: mode,
              onMode: (v) => update(() => mode = v),
              videoQuality: VideoQuality.high1080,
              audioQuality: AudioQuality.k192,
              onVideoQuality: (_) {},
              onAudioQuality: (_) {},
              audioFormat: ClipAudioFormat.mp3,
              onAudioFormat: (_) {},
              share: share,
              onShare: (v) => update(() => share = v),
            ),
          ),
        ),
      ),
    );
    expect(find.text('完成后自动分享'), findsNothing);
    await tester.tap(find.text('音频'));
    await tester.pumpAndSettle();
    expect(mode, SaveMode.audio);
    expect(find.byType(DropdownButton<VideoQuality>), findsNothing);
    expect(find.byType(DropdownButton<AudioQuality>), findsOneWidget);
    expect(find.byType(DropdownButton<ClipAudioFormat>), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(share, true);
    await tester.tap(find.text('视频'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButton<VideoQuality>), findsOneWidget);
    expect(find.byType(DropdownButton<AudioQuality>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completed audio selection deletes only filtered files', (
    tester,
  ) async {
    Get.put<DownloadService>(_Downloads());
    const channel = MethodChannel('PiliNara');
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add('${call.method}:${call.arguments['uri']}');
        return call.method == 'deleteClip' ? true : null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    ClipJob file(String name, {bool audio = true}) =>
        ClipJob(name, (
            audio: audio,
            quality: 0,
            audioFormat: ClipAudioFormat.mp3,
            share: false,
            allParts: false,
          ))
          ..state = ClipState.done
          ..uri = name;
    final jobs = ClipQueue.instance.jobs
      ..addAll([
        file('A'),
        file('B'),
        file('C'),
        file('V', audio: false),
        file('W')..state = ClipState.waiting,
      ]);
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: DownloadTaskView())),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('已完成');
    await tap('音频');
    await tap('A');
    expect(calls, ['openClip:A']);
    await tester.longPress(find.text('A'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1'), findsOneWidget);
    await tap('B');
    expect(find.text('已选 2'), findsOneWidget);
    await tap('删除');
    await tap('取消');
    expect(calls.length, 1);
    await tap('视频');
    await tap('音频');
    await tap('多选');
    expect(find.text('已选 0'), findsOneWidget);
    await tap('全选');
    expect(find.text('已选 3'), findsOneWidget);
    await tap('C');
    await tap('删除');
    await tap('确认');
    expect(calls.skip(1), unorderedEquals(['deleteClip:A', 'deleteClip:B']));
    expect(jobs.map((job) => job.title), ['C', 'V', 'W']);
    expect(find.text('A'), findsNothing);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('多选'), findsOneWidget);
  });

  testWidgets('unified list filters active, failed and completed file jobs', (
    tester,
  ) async {
    Get.put<DownloadService>(_Downloads());
    const video = (
      audio: false,
      quality: 80,
      audioFormat: ClipAudioFormat.mp3,
      share: false,
      allParts: true,
    );
    const audio = (
      audio: true,
      quality: 30280,
      audioFormat: ClipAudioFormat.mp3,
      share: false,
      allParts: true,
    );
    ClipQueue.instance.jobs.addAll([
      ClipJob('完成的视频', video)
        ..state = ClipState.done
        ..uri = 'content://media/1',
      ClipJob('失败的音频', audio)
        ..state = ClipState.failed
        ..message = '网络错误',
      ClipJob('等待的视频', video),
    ]);
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: DownloadTaskView())),
    );
    await tester.pumpAndSettle();
    expect(find.text('失败的音频'), findsOneWidget);
    expect(find.text('等待的视频'), findsOneWidget);
    expect(find.text('完成的视频'), findsNothing);
    expect(find.byTooltip('重试'), findsOneWidget);
    expect(find.byTooltip('取消下载'), findsOneWidget);
    await tester.tap(find.text('音频'));
    await tester.pumpAndSettle();
    expect(find.text('等待的视频'), findsNothing);
    await tester.tap(find.text('已完成'));
    await tester.pumpAndSettle();
    expect(find.text('暂无已完成内容'), findsOneWidget);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('完成的视频'), findsOneWidget);
    expect(find.byTooltip('分享'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
