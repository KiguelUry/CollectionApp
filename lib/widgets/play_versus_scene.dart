import 'package:flutter/material.dart';

/// Un camp de la scène VS : un joueur, ou une équipe et ses membres.
class VersusFighter {
  final String name;
  final Color color;
  final List<String> members;

  const VersusFighter({
    required this.name,
    required this.color,
    this.members = const [],
  });
}

const _gold = Color(0xFFFFC928);

/// Face-à-face à 2, écran de sélection à 3+. Un tap désigne le gagnant.
class PlayVersusScene extends StatelessWidget {
  final List<VersusFighter> fighters;

  /// Noms gagnants en minuscules.
  final Set<String> winners;
  final ValueChanged<String> onTapFighter;

  /// Version sobre : sans fond sombre ni « VS » en relief.
  final bool calm;

  const PlayVersusScene({
    super.key,
    this.calm = false,
    required this.fighters,
    required this.winners,
    required this.onTapFighter,
  });

  @override
  Widget build(BuildContext context) {
    if (fighters.isEmpty) return const SizedBox.shrink();
    if (calm) return fighters.length == 2 ? _duel() : _roster();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B1630), Color(0xFF2A1220)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: fighters.length == 2 ? _duel() : _roster(),
      ),
    );
  }

  Widget _card(VersusFighter fighter, {required bool large}) {
    return _FighterCard(
      key: ValueKey('fighter-${fighter.name}'),
      fighter: fighter,
      large: large,
      calm: calm,
      winner: winners.contains(fighter.name.toLowerCase()),
      onTap: () => onTapFighter(fighter.name),
    );
  }

  Widget _duel() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _card(fighters[0], large: true)),
          Center(
            child: calm
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'vs',
                      key: ValueKey('versus_badge'),
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  )
                : const _VsBadge(),
          ),
          Expanded(child: _card(fighters[1], large: true)),
        ],
      ),
    );
  }

  Widget _roster() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final columns = (constraints.maxWidth / 108).floor().clamp(2, 6);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          alignment: WrapAlignment.center,
          children: [
            for (final fighter in fighters)
              SizedBox(
                width: width.floorToDouble(),
                child: _card(fighter, large: false),
              ),
          ],
        );
      },
    );
  }
}

class _VsBadge extends StatelessWidget {
  const _VsBadge();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        'VS',
        key: ValueKey('versus_badge'),
        style: TextStyle(
          fontSize: 30,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w900,
          color: _gold,
          shadows: [Shadow(color: Color(0xFFE53935), offset: Offset(2, 2))],
        ),
      ),
    );
  }
}

class _FighterCard extends StatelessWidget {
  final VersusFighter fighter;
  final bool large;
  final bool calm;
  final bool winner;
  final VoidCallback onTap;

  const _FighterCard({
    super.key,
    required this.fighter,
    required this.large,
    required this.calm,
    required this.winner,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = fighter.color;
    final initial = fighter.name.characters.first.toUpperCase();
    return Semantics(
      button: true,
      selected: winner,
      label: winner ? '${fighter.name}, gagnant' : fighter.name,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: calm
              ? color.withValues(alpha: winner ? 0.28 : 0.10)
              : null,
          gradient: calm
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: winner ? 0.75 : 0.45),
                    color.withValues(alpha: 0.12),
                  ],
                ),
          border: Border.all(
            color: winner ? _gold : color.withValues(alpha: 0.7),
            width: winner ? (calm ? 2 : 3) : (calm ? 1 : 1.5),
          ),
          boxShadow: winner && !calm
              ? [BoxShadow(color: _gold.withValues(alpha: 0.55), blurRadius: 14)]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 24,
                    child: winner
                        ? const Icon(
                            Icons.workspace_premium,
                            key: ValueKey('winner_crown'),
                            color: _gold,
                            size: 24,
                          )
                        : null,
                  ),
                  CircleAvatar(
                    radius: calm ? (large ? 20 : 16) : (large ? 30 : 20),
                    backgroundColor: color,
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: calm ? (large ? 18 : 14) : (large ? 28 : 18),
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    fighter.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: large ? 16 : 13,
                      fontWeight: FontWeight.w800,
                      color: calm ? null : Colors.white,
                    ),
                  ),
                  if (fighter.members.isNotEmpty)
                    Text(
                      fighter.members.join(', '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: calm ? null : Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
