import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/services/download/clip_source.dart';
import 'package:material_ui/material_ui.dart';

enum SaveMode { cache, video, audio }

class DownloadModeControls extends StatelessWidget {
  const DownloadModeControls({
    super.key,
    required this.mode,
    required this.onMode,
    required this.videoQuality,
    required this.audioQuality,
    required this.onVideoQuality,
    required this.onAudioQuality,
    required this.audioFormat,
    required this.onAudioFormat,
    required this.share,
    required this.onShare,
    this.cacheControl,
    this.allowFiles = true,
  });
  final SaveMode mode;
  final ValueChanged<SaveMode> onMode;
  final VideoQuality videoQuality;
  final AudioQuality audioQuality;
  final ValueChanged<VideoQuality> onVideoQuality;
  final ValueChanged<AudioQuality> onAudioQuality;
  final ClipAudioFormat audioFormat;
  final ValueChanged<ClipAudioFormat> onAudioFormat;
  final bool share;
  final ValueChanged<bool> onShare;
  final Widget? cacheControl;
  final bool allowFiles;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (allowFiles)
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<SaveMode>(
              segments: const [
                ButtonSegment(value: SaveMode.cache, label: Text('普通缓存')),
                ButtonSegment(value: SaveMode.video, label: Text('视频')),
                ButtonSegment(value: SaveMode.audio, label: Text('音频')),
              ],
              showSelectedIcon: false,
              selected: {mode},
              onSelectionChanged: (v) => onMode(v.single),
            ),
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            if (mode != SaveMode.audio)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('画质 '),
                  DropdownButton<VideoQuality>(
                    value: videoQuality,
                    items: [
                      for (final q in VideoQuality.values)
                        DropdownMenuItem(value: q, child: Text(q.desc)),
                    ],
                    onChanged: (q) {
                      if (q != null) onVideoQuality(q);
                    },
                  ),
                ],
              ),
            if (mode != SaveMode.video)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('音质 '),
                  DropdownButton<AudioQuality>(
                    value: audioQuality,
                    items: [
                      for (final q in AudioQuality.values.where(
                        (q) =>
                            mode == SaveMode.cache ||
                            [
                              AudioQuality.k192,
                              AudioQuality.k132,
                              AudioQuality.k64,
                            ].contains(q),
                      ))
                        DropdownMenuItem(value: q, child: Text(q.desc)),
                    ],
                    onChanged: (q) {
                      if (q != null) onAudioQuality(q);
                    },
                  ),
                ],
              ),
            if (mode == SaveMode.audio)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('格式 '),
                  DropdownButton<ClipAudioFormat>(
                    value: audioFormat,
                    items: [
                      for (final format in ClipAudioFormat.values)
                        DropdownMenuItem(
                          value: format,
                          child: Text(format.label),
                        ),
                    ],
                    onChanged: (format) {
                      if (format != null) onAudioFormat(format);
                    },
                  ),
                ],
              ),
            if (mode == SaveMode.cache && cacheControl != null) cacheControl!,
          ],
        ),
        if (mode != SaveMode.cache)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('完成后自动分享'),
            value: share,
            onChanged: onShare,
          ),
      ],
    ),
  );
}
