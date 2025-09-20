import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class PositionData {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
  const PositionData(this.position, this.bufferedPosition, this.duration);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Modern Music Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        textTheme: ThemeData(
          brightness: Brightness.dark,
        ).textTheme.apply(fontFamily: 'SF Pro'),
        sliderTheme: const SliderThemeData(
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
        ),
      ),
      home: const PlayerPage(),
    );
  }
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final AudioPlayer _player;
  late final Stream<PositionData> _positionDataStream;

  final String urlSource =
      'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
  final String assetSource = 'assets/audio/sekali-lagi.mp3';

  bool _useUrl = true; // segmented switch
  bool _isInit = false;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _positionDataStream =
        Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
          _player.positionStream,
          _player.bufferedPositionStream,
          _player.durationStream,
          (position, buffered, duration) =>
              PositionData(position, buffered, duration ?? Duration.zero),
        );
    _init();
  }

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    session.becomingNoisyEventStream.listen((_) => _player.pause());

    await _loadSource();
    setState(() => _isInit = true);
  }

  Future<void> _loadSource() async {
    try {
      await _player.stop();
      if (_useUrl) {
        await _player.setUrl(urlSource);
      } else {
        await _player.setAsset(assetSource);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memuat audio: $e')));
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final two = (int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        titleSpacing: 0,
        title: Text(
          'Now Playing',
          style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('URL'),
                  icon: Icon(Icons.cloud_queue),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Asset'),
                  icon: Icon(Icons.library_music),
                ),
              ],
              selected: {_useUrl},
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
              onSelectionChanged: (set) async {
                setState(() => _useUrl = set.first);
                await _loadSource();
              },
            ),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background blur + gradient overlay
          ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black87],
              stops: [0.2, 1.0],
            ).createShader(rect),
            blendMode: BlendMode.darken,
            child: Image.asset('assets/cover.jpg', fit: BoxFit.cover),
          ),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Container(color: Colors.black.withOpacity(0.25)),
          ),

          // Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  // Album disc card (glass)
                  _Glass(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _AnimatedDisc(player: _player),
                          const SizedBox(height: 16),
                          // Title + subtitle (dummy)
                          Text(
                            _useUrl
                                ? 'SoundHelix — Song 1'
                                : 'Ipang - sekali lagi',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Ipang Lazuardi • Album',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Progress section
                  _Glass(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: StreamBuilder<PositionData>(
                      stream: _positionDataStream,
                      builder: (context, snapshot) {
                        final data =
                            snapshot.data ??
                            const PositionData(
                              Duration.zero,
                              Duration.zero,
                              Duration.zero,
                            );
                        final duration = data.duration.inMilliseconds
                            .toDouble()
                            .clamp(1, double.infinity);
                        final pos = data.position.inMilliseconds
                            .clamp(0, data.duration.inMilliseconds)
                            .toDouble();
                        final buf = data.bufferedPosition.inMilliseconds
                            .clamp(0, data.duration.inMilliseconds)
                            .toDouble();

                        return Column(
                          children: [
                            // Buffered underlay
                            Stack(
                              children: [
                                // buffered
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    disabledActiveTrackColor: cs.surfaceTint
                                        .withOpacity(0.2),
                                    disabledInactiveTrackColor: cs
                                        .surfaceVariant
                                        .withOpacity(0.2),
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 0,
                                    ),
                                    overlayShape:
                                        SliderComponentShape.noOverlay,
                                  ),
                                  child: Slider(
                                    value: buf,
                                    max: duration.toDouble(),
                                    onChanged: null, // read-only
                                  ),
                                ),
                                // position
                                Slider(
                                  value: pos,
                                  max: duration.toDouble(),
                                  onChanged: (v) => _player.seek(
                                    Duration(milliseconds: v.round()),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _fmt(data.position),
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                                Text(
                                  _fmt(data.duration),
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Controls
                  _Glass(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: StreamBuilder<PlayerState>(
                      stream: _player.playerStateStream,
                      builder: (context, snap) {
                        final playing = snap.data?.playing ?? false;
                        final proc = snap.data?.processingState;
                        final loading =
                            proc == ProcessingState.loading ||
                            proc == ProcessingState.buffering;
                        final completed = proc == ProcessingState.completed;

                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              tooltip: 'Rewind 10s',
                              icon: const Icon(Icons.replay_10),
                              onPressed: () async {
                                final p = await _player.position;
                                _player.seek(
                                  p - const Duration(seconds: 10) <
                                          Duration.zero
                                      ? Duration.zero
                                      : p - const Duration(seconds: 10),
                                );
                              },
                            ),
                            FilledButton.tonalIcon(
                              onPressed: loading
                                  ? null
                                  : () async {
                                      if (completed) {
                                        await _player.seek(Duration.zero);
                                        await _player.play();
                                      } else if (playing) {
                                        await _player.pause();
                                      } else {
                                        await _player.play();
                                      }
                                    },
                              icon: Icon(
                                completed
                                    ? Icons.replay
                                    : (playing
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded),
                                size: 28,
                              ),
                              label: Text(
                                completed
                                    ? 'Replay'
                                    : (playing ? 'Pause' : 'Play'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 14,
                                  ),
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Forward 10s',
                              icon: const Icon(Icons.forward_10),
                              onPressed: () async {
                                final d =
                                    await _player.duration ?? Duration.zero;
                                final p = await _player.position;
                                final t = p + const Duration(seconds: 10);
                                _player.seek(t > d ? d : t);
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Loop & volume row
                  _Glass(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        StreamBuilder<LoopMode>(
                          stream: _player.loopModeStream,
                          builder: (context, snap) {
                            final isLoop =
                                (snap.data ?? LoopMode.off) == LoopMode.one;
                            return FilterChip(
                              selected: isLoop,
                              label: const Text('Loop'),
                              onSelected: (v) => _player.setLoopMode(
                                v ? LoopMode.one : LoopMode.off,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 12),
                        const Icon(Icons.volume_down),
                        Expanded(
                          child: StreamBuilder<double>(
                            stream: _player.volumeStream,
                            initialData: _player.volume,
                            builder: (context, snap) {
                              final vol = snap.data ?? 1.0;
                              return Slider(
                                min: 0,
                                max: 1,
                                value: vol,
                                onChanged: _player.setVolume,
                              );
                            },
                          ),
                        ),
                        const Icon(Icons.volume_up),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Mini footer attribution / source
                  AnimatedOpacity(
                    opacity: _isInit ? 1 : 0,
                    duration: const Duration(milliseconds: 500),
                    child: Text(
                      _useUrl ? 'Streaming from URL' : 'Playing local asset',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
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

/// Glass container helper
class _Glass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  const _Glass({required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding ?? const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: cs.surface.withOpacity(0.25),
            border: Border.all(color: Colors.white.withOpacity(0.06)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Animated rotating disc that reacts to playing state
class _AnimatedDisc extends StatelessWidget {
  final AudioPlayer player;
  const _AnimatedDisc({required this.player});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      builder: (context, snap) {
        final playing = snap.data?.playing ?? false;
        final completed =
            snap.data?.processingState == ProcessingState.completed;

        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: (playing && !completed) ? 1 : 0),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
          builder: (context, spin, _) {
            return AnimatedRotation(
              duration: const Duration(milliseconds: 900),
              turns: (playing && !completed) ? 0.02 : 0, // subtle wobble
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      cs.surfaceVariant.withOpacity(0.25),
                      cs.surfaceVariant.withOpacity(0.05),
                    ],
                    center: Alignment.topLeft,
                    radius: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Album art clipped as circle
                    ClipOval(
                      child: Image.asset(
                        'assets/cover.jpg',
                        width: 230,
                        height: 230,
                        fit: BoxFit.cover,
                      ),
                    ),
                    // Center spindle
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white10, width: 2),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
