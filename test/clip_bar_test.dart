import 'package:PiliPlus/pages/download/clip_panel.dart';
import 'package:PiliPlus/services/download/clip_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('player stays interactive when collapsed or fullscreen', (
    tester,
  ) async {
    final queue = ClipQueue.instance;
    const options = (audio: false, quality: 80, share: false, allParts: true);
    final job = ClipJob('测试视频', options)
      ..state = ClipState.downloading
      ..progress = .42;
    queue.jobs.add(job);
    queue.active = job;
    addTearDown(() {
      queue.jobs.clear();
      queue.active = null;
      queue.collapsed = false;
      ClipBar.fullscreen.value = false;
    });
    var taps = 0;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
        ),
        builder: (_, child) => Stack(
          fit: StackFit.expand,
          children: [child!, const ClipBar()],
        ),
      ),
    );
    expect(find.text(job.title), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(find.byIcon(Icons.download), findsOneWidget);
    expect(find.text(job.title), findsNothing);
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
    ClipBar.fullscreen.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.download), findsNothing);
    ClipBar.fullscreen.value = false;
    await tester.pump();
    await tester.tap(find.byIcon(Icons.download));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    expect(job.token.isCancelled, isTrue);
  });
}
