import 'package:collection_app/models/boardgame_shelf_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('migrateIds 24 → 32 conserve les emplacements par section', () {
    final legacy = List<String?>.generate(24, (i) => 'g$i');
    final migrated = BoardgameShelfConfig.migrateIds(legacy);

    expect(migrated.length, 32);
    // Aile gauche : anciennes 0..5 → 0..5, nouvelles 6..7 vides
    for (var i = 0; i < 6; i++) {
      expect(migrated[i], 'g$i');
    }
    expect(migrated[6], isNull);
    expect(migrated[7], isNull);

    // Centre : anciennes 6..17 → 8..19, nouvelles 20..23 vides
    for (var i = 0; i < 12; i++) {
      expect(migrated[8 + i], 'g${6 + i}');
    }
    for (var i = 20; i < 24; i++) {
      expect(migrated[i], isNull);
    }

    // Droite : anciennes 18..23 → 24..29, nouvelles 30..31 vides
    for (var i = 0; i < 6; i++) {
      expect(migrated[24 + i], 'g${18 + i}');
    }
    expect(migrated[30], isNull);
    expect(migrated[31], isNull);
  });

  test('fillEmptySlots complète sans mélanger', () {
    final cfg = BoardgameShelfConfig(
      cubbyItemIds: [
        for (var i = 0; i < 6; i++) 'a$i',
        null,
        null,
        for (var i = 0; i < 12; i++) 'c$i',
        null,
        null,
        null,
        null,
        for (var i = 0; i < 6; i++) 'r$i',
        null,
        null,
      ],
    );
    final filled = cfg.fillEmptySlots(['a0', 'x1', 'x2', 'c0', 'x3', 'x4']);
    expect(filled.cubbyItemIds[6], 'x1');
    expect(filled.cubbyItemIds[7], 'x2');
    expect(filled.cubbyItemIds[20], 'x3');
    expect(filled.cubbyItemIds[21], 'x4');
    // Existants inchangés
    expect(filled.cubbyItemIds[0], 'a0');
    expect(filled.cubbyItemIds[8], 'c0');
  });

  test('indices 32 cases Gauche·Centre·Droite', () {
    expect(BoardgameShelfConfig.leftIndices, List.generate(8, (i) => i));
    expect(BoardgameShelfConfig.centerIndices, List.generate(16, (i) => 8 + i));
    expect(BoardgameShelfConfig.rightIndices, List.generate(8, (i) => 24 + i));
    expect(BoardgameShelfConfig.slotCount, 32);
  });

  test('purgeGhostIds vide les niches sans décaler les autres', () {
    final cfg = BoardgameShelfConfig(
      cubbyItemIds: [
        'keep',
        'ghost',
        null,
        'keep2',
        for (var i = 4; i < 32; i++) null,
      ],
      tableGameIds: ['keep', 'ghost_table', 'keep2'],
    );
    final cleaned = cfg.purgeGhostIds({'keep', 'keep2'});
    expect(cleaned.cubbyItemIds[0], 'keep');
    expect(cleaned.cubbyItemIds[1], isNull);
    expect(cleaned.cubbyItemIds[2], isNull);
    expect(cleaned.cubbyItemIds[3], 'keep2');
    expect(cleaned.tableGameIds, ['keep', 'keep2']);
    // Idempotent
    expect(identical(cleaned.purgeGhostIds({'keep', 'keep2'}), cleaned), isTrue);
  });

  test('purgeGhostIds modèle : collection vide valide nettoie tout', () {
    final cfg = BoardgameShelfConfig(
      cubbyItemIds: ['a', null, 'b'],
      tableGameIds: ['a'],
    );
    final purged = cfg.purgeGhostIds(const {});
    expect(purged.cubbyItemIds.every((e) => e == null), isTrue);
    expect(purged.tableGameIds, isEmpty);
  });

  test('toJson / fromJson conserve version, decor, previews, updatedAt', () {
    final now = DateTime.utc(2026, 12, 15, 22);
    final cfg = BoardgameShelfConfig(
      woodTheme: 'darkWalnut',
      tableTheme: 'blueNeoprene',
      decor: const {'warmMug': true, 'amberCandle': false},
      cubbyItemIds: ['a', null, 'b'],
      cubbyPreviews: [
        const BoardgameShelfCubbyPreview(
          id: 'a',
          title: 'Alpha',
          imageUrl: 'https://example.com/a.png',
        ),
      ],
      updatedAt: now,
    );
    final round = BoardgameShelfConfig.fromJson(cfg.toJson());
    expect(round.version, 1);
    expect(round.woodTheme, 'darkWalnut');
    expect(round.tableTheme, 'blueNeoprene');
    expect(round.decor['amberCandle'], false);
    expect(round.cubbyItemIds[0], 'a');
    expect(round.cubbyItemIds[2], 'b');
    expect(round.cubbyPreviews[0]?.title, 'Alpha');
    expect(round.updatedAt, now);
    expect(round.cubbyItemIds.length, 32);
  });
}
