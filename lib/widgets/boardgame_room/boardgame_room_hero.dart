import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/collection_item.dart';
import '../../utils/boardgame_display.dart';
import 'boardgame_lamp_cord.dart';
import 'boardgame_room_layout.dart';
import 'boardgame_room_props.dart';
import 'boardgame_shelf_u.dart';
import 'boardgame_table_surface.dart';

/// Scène interactive Ludothèque (armoire U + table + props).
class BoardgameRoomHero extends StatefulWidget {
  final List<CollectionItem> owned;
  final void Function(CollectionItem item) onOpenItem;
  final VoidCallback onOpenFingerPick;

  const BoardgameRoomHero({
    super.key,
    required this.owned,
    required this.onOpenItem,
    required this.onOpenFingerPick,
  });

  @override
  State<BoardgameRoomHero> createState() => BoardgameRoomHeroState();
}

class BoardgameRoomHeroState extends State<BoardgameRoomHero> {
  BoardgameRoomCamera _camera = BoardgameRoomCamera.room;
  BoardgameRoomLayout _layout = BoardgameRoomLayout();
  bool _lampOn = true;
  bool _tavern = false;
  bool _ready = false;
  String? _highlightId;

  Map<String, CollectionItem> get _byId => {
        for (final i in widget.owned) i.id: i,
      };

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void didUpdateWidget(covariant BoardgameRoomHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.owned != widget.owned) {
      _layout.seedFromOwned(widget.owned);
      _layout.save();
      setState(() {});
    }
  }

  Future<void> _bootstrap() async {
    final loaded = await BoardgameRoomLayout.load();
    loaded.seedFromOwned(widget.owned);
    await loaded.save();
    if (!mounted) return;
    setState(() {
      _layout = loaded;
      _ready = true;
    });
  }

  void _setCamera(BoardgameRoomCamera c) {
    if (_camera == c) return;
    setState(() => _camera = c);
  }

  Future<void> _persist() async {
    await _layout.save();
    if (mounted) setState(() {});
  }

  void _onBoxTap(String itemId) {
    final item = _byId[itemId];
    if (item == null) return;
    _showBoxSheet(item);
  }

  void _showBoxSheet(CollectionItem item) {
    final onTable = _layout.tableItemIds.contains(item.id);
    final box = _layout.boxOf(item.id);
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
                Text(
                  item.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    formatPlayerCount(item.minPlayers, item.maxPlayers),
                    formatPlayingTime(item.playingTime),
                    if ((item.gamesPlayed ?? 0) > 0)
                      '${item.gamesPlayed} partie${item.gamesPlayed! > 1 ? 's' : ''}',
                  ].whereType<String>().join(' · '),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onOpenItem(item);
                  },
                  child: const Text('Voir la fiche'),
                ),
                const SizedBox(height: 8),
                if (!onTable && box != null)
                  OutlinedButton(
                    onPressed: () {
                      _layout.toggleDisplay(item.id);
                      _persist();
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      box.display == BoardgameBoxDisplay.cover
                          ? 'Basculer en tranche'
                          : 'Basculer en couverture',
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    if (onTable) {
                      _layout.moveToSlot(
                        item.id,
                        '0',
                        BoardgameBoxDisplay.spine,
                      );
                    } else {
                      _layout.moveToTable(item.id);
                      _setCamera(BoardgameRoomCamera.tableZoom);
                    }
                    _persist();
                    Navigator.pop(ctx);
                  },
                  child: Text(onTable ? 'Ranger' : 'Poser sur la table'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _onDrop(String itemId, String toSlot) {
    final prev = _layout.boxOf(itemId)?.display ?? BoardgameBoxDisplay.spine;
    if (toSlot == BoardgameKallax.tableKey) {
      _layout.moveToTable(itemId);
    } else {
      _layout.moveToSlot(itemId, toSlot, prev);
    }
    _persist();
  }

  void _applyChip(BoardgameChipFilter f) {
    final pool = switch (f) {
      BoardgameChipFilter.favorites =>
        widget.owned.where((i) => i.isFavorite).toList(),
      BoardgameChipFilter.neverPlayed =>
        widget.owned.where((i) => (i.gamesPlayed ?? 0) == 0).toList(),
      BoardgameChipFilter.express =>
        widget.owned
            .where((i) => (i.playingTime ?? 999) <= 30 && (i.playingTime ?? 0) > 0)
            .toList(),
    };
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun jeu pour ce filtre')),
      );
      return;
    }
    pool.shuffle();
    final pick = pool.take(6).toList();
    // Remet l’ancienne table en armoire
    final old = [..._layout.tableItemIds];
    for (final id in old) {
      _layout.moveToSlot(id, '0', BoardgameBoxDisplay.spine);
    }
    for (final i in pick) {
      _layout.moveToTable(i.id);
    }
    _setCamera(BoardgameRoomCamera.tableZoom);
    _persist();
  }

  void _rollDice() {
    if (widget.owned.isEmpty) return;
    final item = widget.owned[math.Random().nextInt(widget.owned.length)];
    _layout.moveToTable(item.id);
    setState(() => _highlightId = item.id);
    _setCamera(BoardgameRoomCamera.tableZoom);
    _persist();
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      widget.onOpenItem(item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final h = narrow ? 400.0 : 460.0;
    final shelfFocused = _camera == BoardgameRoomCamera.shelfZoom;
    final tableFocused = _camera == BoardgameRoomCamera.tableZoom;

    return Container(
      key: const ValueKey('boardgame_room_hero'),
      height: h,
      color: const Color(0xFF121214),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Fond
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, 0.2),
                  radius: 1.1,
                  colors: [Color(0xFF19191F), Color(0xFF121214)],
                ),
              ),
            ),
            BoardgameRoomLightLayer(lampOn: _lampOn, tavern: _tavern),

            // Armoire
            if (_ready)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: tableFocused,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 350),
                    opacity: tableFocused ? 0.15 : 1,
                    child: Center(
                      child: GestureDetector(
                        onTap: () {
                          if (_camera == BoardgameRoomCamera.shelfZoom) {
                            _setCamera(BoardgameRoomCamera.room);
                          } else {
                            _setCamera(BoardgameRoomCamera.shelfZoom);
                          }
                        },
                        child: BoardgameShelfU(
                          layout: _layout,
                          byId: _byId,
                          focused: shelfFocused,
                          lampDim: !_lampOn && !_tavern,
                          onSlotTap: (_) =>
                              _setCamera(BoardgameRoomCamera.shelfZoom),
                          onBoxTap: _onBoxTap,
                          onBoxDragStarted: (_, _) {},
                          onBoxDropped: _onDrop,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Table
            if (_ready)
              Positioned(
                left: 0,
                right: 0,
                bottom: shelfFocused ? 56 : 8,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: shelfFocused ? 0.35 : 1,
                  child: BoardgameTableSurface(
                    layout: _layout,
                    byId: _byId,
                    focused: tableFocused,
                    highlightId: _highlightId,
                    onTableTap: () {
                      if (tableFocused) {
                        _setCamera(BoardgameRoomCamera.room);
                      } else {
                        _setCamera(BoardgameRoomCamera.tableZoom);
                      }
                    },
                    onBoxTap: _onBoxTap,
                    onBoxDroppedOnTable: (id) {
                      _layout.moveToTable(id);
                      _persist();
                    },
                  ),
                ),
              ),

            // Props
            Positioned(
              left: 12,
              bottom: shelfFocused ? 64 : 16,
              child: Row(
                children: [
                  BoardgameRoomDice(
                    onRoll: _rollDice,
                    onLongPressFinger: widget.onOpenFingerPick,
                  ),
                  const SizedBox(width: 8),
                  BoardgameRulesBookProp(
                    tone: _layout.woodTone,
                    onToneChanged: (t) {
                      _layout.woodTone = t;
                      _persist();
                    },
                  ),
                ],
              ),
            ),
            Positioned(
              right: 12,
              bottom: shelfFocused ? 64 : 16,
              child: BoardgameRoomChips(onSelect: _applyChip),
            ),

            BoardgameLampCord(
              lampOn: _lampOn,
              tavern: _tavern,
              onLampChanged: (v) => setState(() {
                _lampOn = v;
                if (!v) _tavern = false;
              }),
              onTavernToggle: () {
                setState(() {
                  _tavern = !_tavern;
                  if (_tavern) _lampOn = true;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _tavern
                          ? 'Mode Taverne · Bougie'
                          : 'Taverne éteinte',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),

            // Barre dépôt armoire
            if (shelfFocused)
              Positioned(
                left: 24,
                right: 24,
                bottom: 10,
                child: DragTarget<String>(
                  onWillAcceptWithDetails: (_) => true,
                  onAcceptWithDetails: (d) {
                    _layout.moveToTable(d.data);
                    _setCamera(BoardgameRoomCamera.tableZoom);
                    _persist();
                  },
                  builder: (context, cand, _) {
                    return Material(
                      color: cand.isNotEmpty
                          ? Colors.amber.withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: () => _setCamera(BoardgameRoomCamera.room),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.table_restaurant_rounded,
                                size: 18,
                                color: Colors.amber.shade600,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Déposer sur la table',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _setCamera(BoardgameRoomCamera.room),
                                child: const Text('Retour'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Astuce
            Positioned(
              right: 10,
              bottom: 4,
              child: Text(
                'Astuce : tirez 3× la lampe · appui long sur le dé',
                style: TextStyle(
                  fontSize: 9,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            ),

            if (!_ready)
              const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }
}
