import 'dart:async';
import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../m3u.dart';
import '../widgets.dart';

/// Full-screen player. Up/Down changes channel and Back returns.
/// Films and clips also pause with OK and skip 10 seconds with Left/Right.
class Player extends StatefulWidget {
  final List<Channel> channels;
  final int index;
  const Player({super.key, required this.channels, required this.index});

  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> with WidgetsBindingObserver {
  static const _maxSkips = 5;
  late int _i = widget.index;
  VideoPlayerController? _video;
  bool _failed = false, _showInfo = true, _played = false, _away = false;
  int _retries = 0, _skips = 0, _step = 1;
  Timer? _hide, _retry, _skip;

  Channel get _channel => widget.channels[_i];
  bool get _isFile => isVideoFile(_channel.url);
  bool get _willSkip => widget.channels.length > 1 && _skips < _maxSkips;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
    _play();
  }

  /// Many links do not say what they are. Those are tried as they come first, then as HLS.
  VideoFormat? get _format {
    final u = _channel.url.toLowerCase();
    if (u.contains('.m3u8')) return VideoFormat.hls;
    if (u.contains('.mpd')) return VideoFormat.dash;
    return !_isFile && _retries.isOdd ? VideoFormat.hls : null;
  }

  Future<void> _play() async {
    _retry?.cancel();
    _skip?.cancel();
    final old = _video;
    final v = VideoPlayerController.networkUrl(Uri.parse(_channel.url), formatHint: _format, httpHeaders: _channel.headers);
    setState(() {
      _video = v;
      _failed = false;
    });
    _flashInfo();
    await old?.dispose();
    if (!mounted || _video != v) return; // already on another channel, so never start this one
    try {
      await v.initialize().timeout(const Duration(seconds: 15));
      if (!mounted || _video != v) return;
      v.addListener(() {
        if (_video == v && v.value.hasError) _problem(v);
      });
      if (_away) return; // left with Home while loading: stay silent
      await v.play();
      if (!mounted || _video != v) return;
      setState(() => _played = true);
      _skips = 0;
      Timer(const Duration(seconds: 30), () {
        if (mounted && _video == v && !v.value.hasError) _retries = 0;
      });
    } catch (e) {
      // No answer in 15 seconds: waiting that long again rarely helps, so go on to the next channel.
      if (e is TimeoutException && _video == v && !_played && (_format != null || _isFile)) _retries = 1;
      _problem(v);
    }
  }

  /// A channel that was playing gets three more tries. One that never started gets one, then the next channel plays.
  void _problem(VideoPlayerController v) {
    if (!mounted || _away || _video != v || _failed || (_retry?.isActive ?? false)) return;
    if (_retries < (_played ? 3 : 1)) {
      _retries++;
      _retry = Timer(const Duration(seconds: 1), _play);
      return;
    }
    setState(() => _failed = true);
    if (_willSkip) {
      _skip = Timer(const Duration(seconds: 4), () {
        _skips++;
        _move(_step);
      });
    }
  }

  void _flashInfo() {
    _hide?.cancel();
    setState(() => _showInfo = true);
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showInfo = false);
    });
  }

  void _move(int by) {
    _step = by;
    _i = (_i + by) % widget.channels.length;
    _retries = 0;
    _played = false;
    _play();
  }

  Future<void> _seek(int seconds) async {
    final v = _video!;
    var to = v.value.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (to > v.value.duration) to = v.value.duration;
    _flashInfo();
    await v.seekTo(to);
  }

  void _ok() {
    final v = _video;
    if (_failed) {
      _retries = 0;
      _skips = 0;
      _play();
    } else {
      if (_isFile && v != null && v.value.isInitialized) v.value.isPlaying ? v.pause() : v.play();
      _flashInfo();
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    final file = _isFile && !_failed && (_video?.value.isInitialized ?? false);
    if (file && e is! KeyUpEvent && (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) {
      _seek(k == LogicalKeyboardKey.arrowRight ? 10 : -10);
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelUp) {
      _skips = 0;
      _move(1);
    } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelDown) {
      _skips = 0;
      _move(-1);
    } else if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.mediaPlayPause) {
      _ok();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Stop when the user leaves with Home. On return, go on with a film or rejoin a live channel.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _away = true;
      _retry?.cancel();
      _skip?.cancel();
      _video?.pause();
    } else if (s == AppLifecycleState.resumed && _away) {
      _away = false;
      final v = _video;
      if (_isFile && v != null && v.value.isInitialized && !v.value.hasError) {
        v.play();
      } else {
        _retries = 0;
        _play();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hide?.cancel();
    _retry?.cancel();
    _skip?.cancel();
    _video?.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  static String _time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours > 0 ? '${d.inHours}:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final v = _video;
    final ready = v != null && v.value.isInitialized;
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (ready && !_failed) Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
          if (!ready && !_failed) const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_failed)
            Center(
                child: Text(
                    '${_channel.title} is not available right now.\n'
                    '${_willSkip ? 'Trying the next channel...' : 'Press OK to try again${widget.channels.length > 1 ? ', or Up / Down for another channel' : ''}.'}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, height: 1.5))),
          if (ready && !_failed && (_showInfo || (_isFile && !v.value.isPlaying)))
            _info(v)
          else if (!ready && !_failed)
            _info(null),
        ]),
      ),
    );
  }

  Widget _info(VideoPlayerController? v) => Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          margin: const EdgeInsets.fromLTRB(48, 0, 48, 28),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xE60E0B1A), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(
              width: 112,
              height: 68,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: tileColors[(_i + _i ~/ 5) % tileColors.length], borderRadius: BorderRadius.circular(11)),
              child: Logo(_channel.logo),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                      child: Text(_channel.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
                  if (_channel.quality.isNotEmpty) ...[const SizedBox(width: 10), Badge(_channel.quality)],
                ]),
                const SizedBox(height: 2),
                if (_isFile && v != null)
                  ValueListenableBuilder(
                    valueListenable: v,
                    builder: (_, x, __) => Text('${x.isPlaying ? 'Playing' : 'Paused'}  ${_time(x.position)} / ${_time(x.duration)}',
                        style: const TextStyle(fontSize: 14, color: soft)),
                  )
                else
                  Text(v == null ? 'Loading...' : _channel.groups.join('  ·  '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: soft)),
              ]),
            ),
            if (widget.channels.length > 1) ...[
              const SizedBox(width: 18),
              Text('${_i + 1} of ${widget.channels.length}\nUp / Down: change channel',
                  textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, height: 1.5, color: soft)),
            ],
          ]),
        ),
      );
}
