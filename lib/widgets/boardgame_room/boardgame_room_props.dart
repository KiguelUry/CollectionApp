import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'boardgame_room_layout.dart';

/// Dé 3D : clic = tirage, appui long = jeu du doigt.
class BoardgameRoomDice extends StatefulWidget {
  final VoidCallback onRoll;
  final VoidCallback onLongPressFinger;

  const BoardgameRoomDice({
    super.key,
    required this.onRoll,
    required this.onLongPressFinger,
  });

  @override
  State<BoardgameRoomDice> createState() => _BoardgameRoomDiceState();
}

class _BoardgameRoomDiceState extends State<BoardgameRoomDice>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  double _progress = 0;
  bool _longArmed = false;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  void _startLong() {
    _longArmed = true;
    _progress = 0;
    Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (!_longArmed || !mounted) return false;
      setState(() => _progress = (_progress + 0.06).clamp(0.0, 1.0));
      if (_progress >= 1) {
        _longArmed = false;
        widget.onLongPressFinger();
        setState(() => _progress = 0);
        return false;
      }
      return true;
    });
  }

  void _cancelLong() {
    _longArmed = false;
    if (mounted) setState(() => _progress = 0);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            _spin.forward(from: 0);
            widget.onRoll();
          },
          onLongPressStart: (_) => _startLong(),
          onLongPressEnd: (_) => _cancelLong(),
          onLongPressCancel: _cancelLong,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_progress > 0)
                  CircularProgressIndicator(
                    value: _progress,
                    strokeWidth: 3,
                    color: Colors.amber,
                  ),
                AnimatedBuilder(
                  animation: _spin,
                  builder: (_, child) {
                    final t = Curves.easeOut.transform(_spin.value);
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.002)
                        ..rotateX(t * math.pi * 2)
                        ..rotateY(t * math.pi * 1.4),
                      child: child,
                    );
                  },
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2A2A2E), Color(0xFF0E0E10)],
                      ),
                      border: Border.all(color: const Color(0xFFD4AF37), width: 1.4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.25),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        '⚄',
                        style: TextStyle(
                          fontSize: 22,
                          color: Color(0xFFF5D76E),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Tirage · Doigt',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}

enum BoardgameChipFilter { favorites, neverPlayed, express }

/// 3 jetons poker : Favoris / Jamais joué / Express.
class BoardgameRoomChips extends StatelessWidget {
  final ValueChanged<BoardgameChipFilter> onSelect;

  const BoardgameRoomChips({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 86,
          height: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _chip(0, const Color(0xFFEA580C), Icons.star_rounded,
                  BoardgameChipFilter.favorites),
              _chip(1, const Color(0xFF2563EB), Icons.looks_one_rounded,
                  BoardgameChipFilter.neverPlayed),
              _chip(2, const Color(0xFF7C3AED), Icons.bolt_rounded,
                  BoardgameChipFilter.express, glow: true),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Express <30m',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  Widget _chip(
    int i,
    Color color,
    IconData icon,
    BoardgameChipFilter filter, {
    bool glow = false,
  }) {
    return Positioned(
      left: i * 18.0,
      top: i == 2 ? 0 : 6.0 - i,
      child: GestureDetector(
        onTap: () => onSelect(filter),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: Colors.white24, width: 2),
            boxShadow: [
              if (glow)
                BoxShadow(
                  color: color.withValues(alpha: 0.7),
                  blurRadius: 14,
                ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}

/// Livre de règles → teintes de bois (Passe 2 placeholder).
class BoardgameRulesBookProp extends StatelessWidget {
  final BoardgameWoodTone tone;
  final ValueChanged<BoardgameWoodTone> onToneChanged;

  const BoardgameRulesBookProp({
    super.key,
    required this.tone,
    required this.onToneChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Règles / bois',
          onPressed: () => _open(context),
          icon: Container(
            width: 36,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF6B4226),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFD4AF37), width: 1),
            ),
            child: const Icon(Icons.menu_book_rounded, color: Color(0xFFFDE68A), size: 20),
          ),
        ),
        Text(
          'Règles',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  void _open(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1F),
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Teinte de l’armoire',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 12),
                for (final t in BoardgameWoodTone.values)
                  ListTile(
                    selected: t == tone,
                    leading: CircleAvatar(backgroundColor: woodSwatch(t)),
                    title: Text(switch (t) {
                      BoardgameWoodTone.rustic => 'Bois rustique',
                      BoardgameWoodTone.lightOak => 'Chêne clair',
                      BoardgameWoodTone.darkWalnut => 'Noyer sombre',
                    }),
                    onTap: () {
                      onToneChanged(t);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Color woodSwatch(BoardgameWoodTone t) => switch (t) {
      BoardgameWoodTone.rustic => const Color(0xFF8B6914),
      BoardgameWoodTone.lightOak => const Color(0xFFC4A574),
      BoardgameWoodTone.darkWalnut => const Color(0xFF4A3020),
    };
