import 'dart:convert';

import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/utils/storage_utils.dart';
import 'package:get/get.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class SubtitleListSheet extends StatefulWidget {
  const SubtitleListSheet({super.key, required this.subtitles, this.heroTag});

  final List<Subtitle> subtitles;
  final String? heroTag;

  @override
  State<SubtitleListSheet> createState() => _SubtitleListSheetState();
}

class _SubtitleListSheetState extends State<SubtitleListSheet> {
  int selectedIndex = 0;
  List<Map<String, dynamic>> body = const [];
  bool loading = false;
  String? error;
  int requestId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.subtitles.isNotEmpty) {
      _loadSubtitle(0);
    }
  }

  Future<void> _loadSubtitle(int index) async {
    final request = ++requestId;
    final url = widget.subtitles[index].subtitleUrl;
    setState(() {
      selectedIndex = index;
      body = const [];
      loading = true;
      error = null;
    });
    try {
      if (url == null || url.isEmpty) {
        throw StateError('字幕地址不可用');
      }
      final result = await VideoHttp.fetchSubtitleBody(url);
      if (!mounted || requestId != request) return;
      if (result == null) throw StateError('获取字幕数据失败');
      setState(() {
        body = result.cast<Map<String, dynamic>>();
        loading = false;
      });
    } catch (e) {
      if (!mounted || requestId != request) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  String _timestamp(num seconds) {
    final total = seconds.floor();
    final hours = total ~/ 3600;
    final minutes = total % 3600 ~/ 60;
    final secs = total % 60;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}'
        : '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _srtTime(num seconds) {
    final ms = (seconds * 1000).round();
    final hours = ms ~/ 3600000;
    final minutes = ms % 3600000 ~/ 60000;
    final secs = ms % 60000 ~/ 1000;
    final millis = ms % 1000;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(hours)}:${two(minutes)}:${two(secs)},${millis.toString().padLeft(3, '0')}';
  }

  String _exportText() {
    var index = 0;
    return body
        .map((item) {
          final content = (item['content'] as String? ?? '').trim();
          if (content.isEmpty) return '';
          final start = (item['from'] as num).toDouble();
          final end = start + ((item['to'] as num?)?.toDouble() ?? 2);
          index++;
          return '$index\n${_srtTime(start)} --> ${_srtTime(end)}\n$content';
        })
        .where((entry) => entry.isNotEmpty)
        .join('\n\n');
  }

  Future<void> _exportSrt() async {
    final text = _exportText();
    if (text.isEmpty) return;
    final language = widget.subtitles[selectedIndex].lan.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    await StorageUtils.saveBytes2File(
      name: 'subtitle_$language.srt',
      bytes: Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]),
    );
  }

  Future<void> _seek(num seconds) async {
    final tag = widget.heroTag;
    if (tag == null) return;
    try {
      await Get.find<VideoDetailController>(tag: tag).seekTo(
        Duration(milliseconds: (seconds * 1000).round()),
        userInitiated: false,
      );
    } catch (_) {}
  }

  String _copyText() => body
      .map(
        (item) =>
            '[${_timestamp(item['from'] as num)}] ${(item['content'] as String? ?? '').trim()}',
      )
      .where((line) => !line.endsWith('] '))
      .join('\n');

  Future<void> _copyAll() async {
    final text = _copyText();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    SmartDialog.showToast('已复制到剪贴板');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('视频字幕', style: TextStyle(fontSize: 18)),
                  ),
                  if (body.isNotEmpty) ...[
                    IconButton(
                      tooltip: '复制全部字幕',
                      onPressed: _copyAll,
                      icon: const Icon(Icons.copy),
                    ),
                    IconButton(
                      tooltip: '导出为 SRT',
                      onPressed: _exportSrt,
                      icon: const Icon(Icons.file_download_outlined),
                    ),
                  ],
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (widget.subtitles.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: selectedIndex,
                  items: [
                    for (var i = 0; i < widget.subtitles.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          widget.subtitles[i].lanDoc ?? widget.subtitles[i].lan,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null && value != selectedIndex) {
                      _loadSubtitle(value);
                    }
                  },
                ),
              )
            else if (widget.subtitles.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    widget.subtitles.first.lanDoc ?? widget.subtitles.first.lan,
                    style: TextStyle(color: colorScheme.secondary),
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: widget.subtitles.isEmpty
                  ? const Center(child: Text('当前视频没有可用字幕'))
                  : loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () => _loadSubtitle(selectedIndex),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : body.isEmpty
                  ? const Center(child: Text('字幕内容为空'))
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: body.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = body[index];
                        final content = (item['content'] as String? ?? '')
                            .trim();
                        if (content.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 2,
                                  right: 12,
                                ),
                                child: TextButton(
                                  onPressed: widget.heroTag == null
                                      ? null
                                      : () => _seek(item['from'] as num),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    alignment: Alignment.topLeft,
                                  ),
                                  child: Text(
                                    _timestamp(item['from'] as num),
                                    style: TextStyle(
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(child: SelectableText(content)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
