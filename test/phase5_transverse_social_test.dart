import 'package:collection_app/models/collection_category.dart';
import 'package:collection_app/models/collection_item.dart';
import 'package:collection_app/models/friend_choice.dart';
import 'package:collection_app/screens/friends_screen.dart';
import 'package:collection_app/screens/groups_screen.dart';
import 'package:collection_app/screens/loans_and_trades_screen.dart';
import 'package:collection_app/screens/stats_screen.dart';
import 'package:collection_app/theme/app_theme.dart';
import 'package:collection_app/utils/friend_catalog_match.dart';
import 'package:collection_app/utils/media_friend_ownership.dart';
import 'package:collection_app/utils/physical_loan.dart';
import 'package:collection_app/widgets/centered_content_container.dart';
import 'package:collection_app/widgets/collection_item_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen,
  Size size,
) async {
  await _setSize(tester, size);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: screen,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

CollectionItem _media({
  required String id,
  required String title,
  required CollectionCategory category,
  bool wishlist = false,
  Map<String, dynamic>? metadata,
  String? loanedToName,
}) {
  return CollectionItem(
    id: id,
    title: title,
    category: category,
    isWishlist: wishlist,
    quantity: wishlist ? 0 : 1,
    metadata: metadata,
    loanedToName: loanedToName,
    loanedAt: loanedToName == null ? null : DateTime(2026, 12, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('écrans transverses sans overflow', () {
    for (final size in const [Size(360, 800), Size(1440, 900)]) {
      final label = '${size.width.toInt()}×${size.height.toInt()}';

      testWidgets('Statistiques $label', (tester) async {
        await _pumpScreen(tester, const StatsScreen(), size);
        expect(tester.takeException(), isNull);
        expect(find.text('Statistiques'), findsOneWidget);
        expect(find.byType(CenteredContentContainer), findsWidgets);
        expect(find.byType(ListView), findsWidgets);
      });

      testWidgets('Prêts & échanges $label', (tester) async {
        await _pumpScreen(tester, const LoansAndTradesScreen(), size);
        expect(tester.takeException(), isNull);
        expect(find.text('Prêts & échanges'), findsOneWidget);
        expect(find.text('Prêts'), findsWidgets);
      });

      testWidgets('Amis $label', (tester) async {
        await _pumpScreen(tester, const FriendsScreen(), size);
        expect(tester.takeException(), isNull);
        expect(find.text('Échos'), findsOneWidget);
      });

      testWidgets('Groupes $label', (tester) async {
        await _pumpScreen(tester, const GroupsScreen(), size);
        expect(tester.takeException(), isNull);
        expect(find.text('Gérer mes groupes'), findsOneWidget);
        expect(find.byType(CenteredContentContainer), findsWidgets);
      });
    }
  });

  group('Amis qui l’ont — Jeux vidéo & Films', () {
    const lea = FriendChoice(profileId: 'lea', username: 'Lea');
    const max = FriendChoice(profileId: 'max', username: 'Max');

    test('matche un jeu wishlist sur rawg_id même si le titre diffère', () {
      final wish = _media(
        id: 'w1',
        title: 'Zelda BOTW',
        category: CollectionCategory.videogame,
        wishlist: true,
        metadata: const {'rawg_id': '22511'},
      );
      final hits = friendsWhoOwnItem(wish, [
        FriendCatalogHit(
          friend: lea,
          shareCollections: true,
          item: _media(
            id: 'a',
            title: 'The Legend of Zelda: Breath of the Wild',
            category: CollectionCategory.videogame,
            metadata: const {'rawg_id': '22511'},
          ),
        ),
        FriendCatalogHit(
          friend: max,
          shareCollections: true,
          item: _media(
            id: 'b',
            title: 'Hades',
            category: CollectionCategory.videogame,
            metadata: const {'rawg_id': '1'},
          ),
        ),
      ]);
      expect(hits, hasLength(1));
      expect(hits.single.friend.username, 'Lea');
      expect(friendWhoHaveBadgeLabel(hits), 'Lea');
    });

    test('matche un film sur tmdb_id et ignore wishlist / vendu', () {
      final wish = _media(
        id: 'w2',
        title: 'Dune',
        category: CollectionCategory.movie,
        wishlist: true,
        metadata: const {'tmdb_id': '438631'},
      );
      final hits = friendsWhoOwnItem(wish, [
        FriendCatalogHit(
          friend: lea,
          shareCollections: true,
          item: _media(
            id: 'm1',
            title: 'Dune (2021)',
            category: CollectionCategory.movie,
            metadata: const {'tmdb_id': '438631'},
          ),
        ),
        FriendCatalogHit(
          friend: max,
          shareCollections: true,
          item: CollectionItem(
            id: 'm2',
            title: 'Dune',
            category: CollectionCategory.movie,
            isWishlist: true,
            metadata: const {'tmdb_id': '438631'},
          ),
        ),
      ]);
      expect(hits, hasLength(1));
      expect(friendWhoHaveBadgeLabel(const []), isNull);
      expect(
        friendWhoHaveBadgeLabel([
          hits.single,
          FriendCatalogHit(
            friend: max,
            shareCollections: true,
            item: _media(
              id: 'm3',
              title: 'Dune',
              category: CollectionCategory.movie,
            ),
          ),
        ]),
        '2 amis',
      );
    });

    test('catalogue non partagé : aucun hit si la liste visible est vide', () {
      final wish = _media(
        id: 'w3',
        title: 'Hades',
        category: CollectionCategory.videogame,
        wishlist: true,
      );
      expect(friendsWhoOwnItem(wish, const []), isEmpty);
    });
  });

  group('prêt physique JV / Films', () {
    test('autorise un jeu console et un Blu-ray, refuse Steam seul', () {
      expect(
        collectionItemIsPhysicalLendable(
          _media(
            id: 'g1',
            title: 'Mario',
            category: CollectionCategory.videogame,
            metadata: const {
              'platform_ids': ['switch'],
            },
          ),
        ),
        isTrue,
      );
      expect(
        collectionItemIsPhysicalLendable(
          _media(
            id: 'mv',
            title: 'Dune',
            category: CollectionCategory.movie,
            metadata: const {'physical_format': 'bluray'},
          ),
        ),
        isTrue,
      );
      expect(
        collectionItemIsPhysicalLendable(
          _media(
            id: 'st',
            title: 'Hades',
            category: CollectionCategory.videogame,
            metadata: const {
              'platform_ids': ['pc'],
              'steam_appid': '1145360',
            },
          ),
        ),
        isFalse,
      );
    });

    testWidgets('badge Prêté à Nom sans overflow ni scroll horizontal',
        (tester) async {
      await _setSize(tester, const Size(360, 800));
      final item = _media(
        id: 'loan',
        title: 'Zelda',
        category: CollectionCategory.videogame,
        loanedToName: 'Alexandre-Jean',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                height: 240,
                child: CollectionItemTile(
                  item: item,
                  category: CollectionCategory.videogame,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Prêté à Alexandre-Jean'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CollectionItemTile),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
    });

    testWidgets('puce ami seulement si au moins un ami l’a', (tester) async {
      await _setSize(tester, const Size(360, 800));
      final wish = _media(
        id: 'wish',
        title: 'Dune',
        category: CollectionCategory.movie,
        wishlist: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                height: 260,
                child: CollectionItemTile(
                  item: wish,
                  category: CollectionCategory.movie,
                  friendOwnerBadge: 'Lea',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Lea'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                height: 260,
                child: CollectionItemTile(
                  item: wish,
                  category: CollectionCategory.movie,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Lea'), findsNothing);
    });
  });
}
