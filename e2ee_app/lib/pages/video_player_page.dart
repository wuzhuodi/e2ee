import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../chat_client.dart';
import '../l10n/app_locale.dart';
import '../temp_cleanup.dart';

/// 移动端内置全屏视频播放页（支持播放/暂停、进度拖动、保存到相册及锁屏自动停播退出）。
class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.file,
    required this.title,
    this.onSave,
    this.deleteFileOnDispose = false,
    this.client,
  });

  final File file;
  final String title;
  final Future<void> Function(BuildContext feedbackContext)? onSave;
  final bool deleteFileOnDispose;
  final ChatClient? client;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _saving = false;
  bool _closedOnLock = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(widget.file);
    _controller.addListener(_onTick);
    widget.client?.addListener(_onClientChanged);
    _init();
  }

  void _onClientChanged() {
    final c = widget.client;
    if (c == null || !c.isLocked || _closedOnLock) return;
    _closedOnLock = true;
    try {
      _controller.pause();
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _init() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
      await _controller.play();
    } catch (e) {
      debugPrint('视频播放失败: $e');
      if (!mounted) return;
      setState(() => _error = context.l10n.chatVideoPlayError);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.client?.removeListener(_onClientChanged);
    _controller.removeListener(_onTick);
    final fileToDelete = widget.deleteFileOnDispose ? widget.file : null;
    _controller.dispose().whenComplete(() async {
      if (fileToDelete != null) {
        await TempPreviewCleaner.deleteQuietly(fileToDelete);
      }
    });
    super.dispose();
  }

  void _togglePlay() {
    if (!_initialized) return;
    final v = _controller.value;
    if (v.isPlaying) {
      _controller.pause();
    } else {
      if (v.duration > Duration.zero && v.position >= v.duration) {
        _controller.seekTo(Duration.zero);
      }
      _controller.play();
    }
  }

  String _fmt(Duration d) {
    final totalSec = d.inSeconds;
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _handleSave(BuildContext scaffoldCtx) async {
    if (_saving || widget.onSave == null) return;
    setState(() => _saving = true);
    try {
      await TempPreviewCleaner.savePreview(widget.file, () => widget.onSave!(scaffoldCtx));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _controller.value;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (widget.onSave != null)
            Builder(
              builder: (scaffoldCtx) => IconButton(
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.download_outlined),
                tooltip: context.l10n.chatSaveToGalleryButton,
                onPressed: _saving ? null : () => _handleSave(scaffoldCtx),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : !_initialized
                      ? const CircularProgressIndicator(color: Colors.white)
                      : GestureDetector(
                          onTap: _togglePlay,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              AspectRatio(
                                aspectRatio: v.aspectRatio > 0
                                    ? v.aspectRatio
                                    : 16 / 9,
                                child: VideoPlayer(_controller),
                              ),
                              if (!v.isPlaying)
                                Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.black45,
                                    shape: BoxShape.circle,
                                  ),
                                  padding: const EdgeInsets.all(14),
                                  child: const Icon(
                                    Icons.play_arrow,
                                    color: Colors.white,
                                    size: 48,
                                  ),
                                ),
                            ],
                          ),
                        ),
            ),
          ),
          if (_initialized)
            SafeArea(
              top: false,
              child: Container(
                color: Colors.black87,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VideoProgressIndicator(
                      _controller,
                      allowScrubbing: true,
                      colors: VideoProgressColors(
                        playedColor: Theme.of(context).colorScheme.primary,
                        bufferedColor: Colors.white38,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            v.isPlaying ? Icons.pause : Icons.play_arrow,
                            color: Colors.white,
                          ),
                          onPressed: _togglePlay,
                        ),
                        Text(
                          '${_fmt(v.position)} / ${_fmt(v.duration)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
