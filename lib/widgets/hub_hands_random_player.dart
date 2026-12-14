import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class HubHandsClip {
  final String asset;
  final String label;

  const HubHandsClip({required this.asset, required this.label});
}

/// Pool de micro-anims IA (mains illustrées) — enchaînement aléatoire.
class HubHandsRandomPlayer extends StatefulWidget {
  final BorderRadius borderRadius;

  const HubHandsRandomPlayer({
    super.key,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  static const posterAsset = 'assets/hub_hands/hero.jpg';

  static const clips = <HubHandsClip>[
    HubHandsClip(
      asset: 'assets/hub_hands/fan_cards.mp4',
      label: 'Éventail',
    ),
    HubHandsClip(
      asset: 'assets/hub_hands/chip_finger_spin.mp4',
      label: 'Jeton',
    ),
    HubHandsClip(
      asset: 'assets/hub_hands/card_vanish.mp4',
      label: 'Disparition',
    ),
    HubHandsClip(
      asset: 'assets/hub_hands/pawn_twirl.mp4',
      label: 'Pion',
    ),
    HubHandsClip(
      asset: 'assets/hub_hands/tap_dice.mp4',
      label: 'Dé',
    ),
  ];

  @override
  State<HubHandsRandomPlayer> createState() => _HubHandsRandomPlayerState();
}

class _HubHandsRandomPlayerState extends State<HubHandsRandomPlayer> {
  VideoPlayerController? _controller;
  int _index = -1;
  String _label = '';
  bool _ready = false;
  bool _failed = false;
  bool _advancing = false;
  final _rng = math.Random();

  @override
  void initState() {
    super.initState();
    _playRandom();
  }

  @override
  void dispose() {
    _detach(_controller);
    _controller?.dispose();
    super.dispose();
  }

  void _detach(VideoPlayerController? c) {
    c?.removeListener(_onTick);
  }

  void _onTick() {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _advancing) return;
    final d = c.value.duration;
    final p = c.value.position;
    if (d.inMilliseconds <= 0) return;
    if (p >= d - const Duration(milliseconds: 100)) {
      _advancing = true;
      _playRandom(exclude: _index);
    }
  }

  Future<void> _playRandom({int? exclude}) async {
    if (HubHandsRandomPlayer.clips.isEmpty) return;
    var next = _rng.nextInt(HubHandsRandomPlayer.clips.length);
    if (HubHandsRandomPlayer.clips.length > 1 && exclude != null) {
      while (next == exclude) {
        next = _rng.nextInt(HubHandsRandomPlayer.clips.length);
      }
    }
    await _playAt(next);
  }

  Future<void> _playAt(int i) async {
    final clip = HubHandsRandomPlayer.clips[i];
    final old = _controller;
    _detach(old);
    if (mounted) {
      setState(() {
        _index = i;
        _label = clip.label;
        _ready = false;
        _failed = false;
      });
    }

    final next = VideoPlayerController.asset(clip.asset);
    try {
      await next.initialize();
      await next.setVolume(0);
      await next.setLooping(false);
      next.addListener(_onTick);
      await next.play();
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        _controller = next;
        _ready = true;
        _advancing = false;
      });
      await old?.dispose();
    } catch (_) {
      await next.dispose();
      if (!mounted) return;
      setState(() {
        _failed = true;
        _ready = false;
        _advancing = false;
      });
      await old?.dispose();
      _controller = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              HubHandsRandomPlayer.posterAsset,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  ColoredBox(color: Colors.grey.shade900),
            ),
            if (_ready && _controller != null)
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: _controller!.value.size.width,
                  height: _controller!.value.size.height,
                  child: VideoPlayer(_controller!),
                ),
              ),
            if (!_ready && !_failed)
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            Positioned(
              left: 10,
              bottom: 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    _failed ? 'Still' : _label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 6,
              bottom: 4,
              child: IconButton(
                tooltip: 'Autre anim',
                onPressed: () {
                  _advancing = true;
                  _playRandom(exclude: _index);
                },
                icon: const Icon(
                  Icons.shuffle_rounded,
                  color: Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
