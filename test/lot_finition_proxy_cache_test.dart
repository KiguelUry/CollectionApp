import 'dart:io';

import 'package:collection_app/models/card_subcategory.dart';
import 'package:collection_app/services/collection_refresh.dart';
import 'package:collection_app/services/discogs_service.dart';
import 'package:collection_app/services/inventory_service.dart';
import 'package:collection_app/services/swu_db_service.dart';
import 'package:collection_app/utils/debounced_save.dart';
import 'package:collection_app/utils/keyed_catalog_proxy.dart';
import 'package:collection_app/utils/tcg_set_image_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Web : Discogs, TMDB et Rebrickable passent par le proxy sans clé', () {
    final discogs = catalogApiUri(
      Uri.https('api.discogs.com', '/database/search', {
        'q': 'daft punk',
        'token': 'secret',
      }),
      web: true,
    );
    final tmdb = catalogApiUri(
      Uri.https('api.themoviedb.org', '/3/search/movie', {
        'query': 'dune',
        'api_key': 'secret',
      }),
      web: true,
    );
    final lego = catalogApiUri(
      Uri.https('rebrickable.com', '/api/v3/lego/sets/', {
        'search': 'falcon',
        'key': 'secret',
      }),
      web: true,
    );

    for (final uri in [discogs, tmdb, lego]) {
      expect(uri.host, 'paloma-catalog-proxy.kilian-ury.workers.dev');
      expect(uri.queryParameters['url'], isNot(contains('secret')));
      expect(uri.queryParameters.containsKey('api_key'), isFalse);
    }
    expect(discogs.queryParameters['url'], contains('api.discogs.com'));
    expect(tmdb.queryParameters['url'], contains('api.themoviedb.org'));
    expect(lego.queryParameters['url'], contains('rebrickable.com'));
    expect(catalogUsesServerSecret(web: true), isTrue);
    expect(catalogUsesServerSecret(web: false), isFalse);

    final native = catalogApiUri(
      Uri.https('api.themoviedb.org', '/3/search/movie', {'api_key': 'local'}),
      web: false,
    );
    expect(native.host, 'api.themoviedb.org');
    expect(native.queryParameters['api_key'], 'local');
  });

  test('Worker : routes Discogs, TMDB, Rebrickable et SWU-DB', () {
    final source = File(
      'cloudflare/paloma-catalog-proxy.js',
    ).readAsStringSync();
    for (final host in [
      'api.discogs.com',
      'api.themoviedb.org',
      'rebrickable.com',
      'api.swu-db.com',
    ]) {
      expect(source, contains('"$host"'));
    }
    expect(source, contains('env.DISCOGS_TOKEN'));
    expect(source, contains('env.TMDB_API_KEY'));
    expect(source, contains('env.REBRICKABLE_API_KEY'));
    expect(source, contains('Discogs token='));
    expect(
      source,
      contains('Paloma/1.3 +https://github.com/KiguelUry/CollectionApp'),
    );
  });

  test(
    'ajout jeu vidéo ou film : le cache inventaire est invalidé tout de suite',
    () {
      final movie = File('lib/utils/movie_quick_add.dart').readAsStringSync();
      final game = File(
        'lib/utils/videogame_quick_add.dart',
      ).readAsStringSync();
      expect(movie, contains("CollectionRefresh.instance.bump(category: 'movie')"));
      expect(
        game,
        contains("CollectionRefresh.instance.bump(category: 'videogame')"),
      );

      var notified = 0;
      void listener() => notified++;
      CollectionRefresh.instance.addListener(listener);
      addTearDown(() => CollectionRefresh.instance.removeListener(listener));
      CollectionRefresh.instance.bump();
      expect(notified, 1);
      InventoryService.invalidateCache();
    },
  );

  test('prix Discogs : nombre ou objet {value, currency}', () {
    expect(parseDiscogsPrice(12.5), 12.5);
    expect(parseDiscogsPrice('9,90'), 9.9);
    expect(parseDiscogsPrice({'value': 18.4, 'currency': 'EUR'}), 18.4);
    expect(discogsPriceCurrency({'value': 18.4, 'currency': 'EUR'}), 'EUR');
    expect(parseDiscogsPrice({'currency': 'EUR'}), isNull);
  });

  test('sortie rapide : la sauvegarde en attente est flushée', () {
    final save = DebouncedSave();
    var writes = 0;
    save.schedule(const Duration(seconds: 5), () => writes++);
    expect(save.flush(() => writes++), isTrue);
    expect(writes, 1);
    expect(save.flush(() => writes++), isFalse);
    expect(writes, 1);

    final detail = File(
      'lib/screens/item_detail_screen.dart',
    ).readAsStringSync();
    expect(detail, contains('flushPendingSave'));
    expect(detail, contains('onPopInvokedWithResult'));
  });

  test('logos Pokémon me05, et repli sombre pour MEP MEE me06 30th', () {
    final me05 = tcgSetLogoCandidates(
      subcategory: CardSubcategory.pokemon,
      setId: 'me05',
      seriesId: 'me',
    );
    expect(
      me05.where((u) => u.contains('assets.tcgdex.net')),
      isEmpty,
    );
    expect(
      tcgSetLogoCandidates(
        subcategory: CardSubcategory.pokemon,
        setId: 'me05',
        seriesId: 'me',
        imageUrl: 'https://assets.tcgdex.net/fr/me/me05/logo',
      ),
      contains('https://assets.tcgdex.net/fr/me/me05/logo.webp'),
    );

    for (final id in ['mep', 'mee', 'me06', '30th', 'MEP']) {
      expect(
        tcgSetLogoCandidates(
          subcategory: CardSubcategory.pokemon,
          setId: id,
          seriesId: inferTcgdexSeriesId(id),
          imageUrl:
              'https://assets.tcgdex.net/fr/me/${id.toLowerCase()}/logo.webp',
        ),
        isEmpty,
        reason: id,
      );
    }
    expect(inferTcgdexSeriesId('30th'), 'me');
  });

  test('catalogue Star Wars Unlimited : parse des sets SWU-DB', () {
    final sets = SwuDbService.parseSets([
      {
        'setId': 'SOR',
        'fullName': 'Spark of Rebellion',
        'isBaseSet': true,
        'releaseDate': '3/8/24',
        'numberCards': 252,
      },
      {'setId': 'P25', 'fullName': '2025 Promos', 'numberCards': 36},
    ]);
    expect(sets, hasLength(2));
    expect(sets.first.id, 'SOR');
    expect(sets.first.seriesName, 'Extensions');
    expect(sets.first.releaseDate, '2024-03-08');
    expect(sets.last.seriesName, 'Promos & spéciaux');

    final swu = catalogApiUri(
      Uri.parse('https://api.swu-db.com/sets'),
      web: true,
    );
    expect(swu.host, 'paloma-catalog-proxy.kilian-ury.workers.dev');
    expect(swu.queryParameters['url'], 'https://api.swu-db.com/sets');
  });
}
