import 'package:collection_app/models/boardgame_shelf_config.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/widgets/boardgame_kallax_wood.dart';
import 'package:collection_app/widgets/boardgame_shelf_showcase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BoardgameShelfConfig filledConfig() {
    return BoardgameShelfConfig(
      cubbyItemIds: [
        for (var i = 0; i < 32; i++) (i % 5 == 0 ? 'id$i' : null),
      ],
      cubbyPreviews: [
        for (var i = 0; i < 32; i++)
          i % 5 == 0
              ? BoardgameShelfCubbyPreview(
                  id: 'id$i',
                  title: 'Jeu $i',
                  imageUrl: null,
                )
              : null,
      ],
    );
  }

  Map<String, CollectionItem> itemsMap() => {
        for (var i = 0; i < 32; i++)
          if (i % 5 == 0)
            'id$i': CollectionItem(
              id: 'id$i',
              title: 'Jeu $i',
              category: CollectionCategory.boardgame,
              isWishlist: false,
              quantity: 1,
            ),
      };

  testWidgets('showcase desktop affiche le titre et le compteur', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF121214),
          body: BoardgameShelfShowcase(
            config: filledConfig(),
            itemsById: itemsMap(),
            onCustomize: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Ludothèque'), findsOneWidget);
    expect(find.textContaining('/ 32'), findsOneWidget);
    expect(find.text('Personnaliser'), findsOneWidget);

    final grids = tester
        .renderObjectList<RenderBox>(find.byType(KallaxSquareGrid))
        .toList()
      ..sort((a, b) => a.localToGlobal(Offset.zero).dx
          .compareTo(b.localToGlobal(Offset.zero).dx));
    expect(grids, hasLength(3));
    final left = grids[0];
    final center = grids[1];
    final right = grids[2];
    final leftRight = left.localToGlobal(Offset(left.size.width, 0)).dx;
    final centerLeft = center.localToGlobal(Offset.zero).dx;
    final centerRight = center.localToGlobal(Offset(center.size.width, 0)).dx;
    final rightLeft = right.localToGlobal(Offset.zero).dx;
    expect(centerLeft - leftRight, lessThan(28));
    expect(rightLeft - centerRight, lessThan(28));

    // Les 4 rangées tiennent dans la hauteur de mise en page (bas visible).
    final showcaseBottom =
        tester.getRect(find.byType(BoardgameShelfShowcase)).bottom;
    final gridBottom = center.localToGlobal(Offset(0, center.size.height)).dy;
    expect(gridBottom, lessThanOrEqualTo(showcaseBottom + 0.5));
    expect(center.size.height, greaterThan(220));
  });

  testWidgets('showcase mobile 360×800 PageView sans overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    FlutterErrorDetails? overflow;
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) overflow ??= d;
      old?.call(d);
    };
    addTearDown(() => FlutterError.onError = old);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF121214),
          body: SingleChildScrollView(
            child: BoardgameShelfShowcase(
              config: filledConfig(),
              itemsById: itemsMap(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(overflow, isNull, reason: overflow?.exceptionAsString());
    expect(find.text('Centre'), findsOneWidget);
    expect(find.text('Gauche'), findsOneWidget);
    expect(find.text('Droite'), findsOneWidget);
  });
}
