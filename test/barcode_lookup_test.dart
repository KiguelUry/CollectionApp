import 'package:collection_app/services/catalog_unavailable_exception.dart';
import 'package:collection_app/services/discogs_service.dart';
import 'package:collection_app/services/discogs_token_store.dart';
import 'package:collection_app/services/media_catalog_service.dart';
import 'package:collection_app/widgets/barcode_lookup_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _empty = '{"results":[],"releases":[]}';

Future<T> _withCatalogs<T>(
  Future<T> Function() body, {
  int discogs = 200,
  int musicbrainz = 200,
}) {
  return http.runWithClient(
    body,
    () => MockClient((request) async {
      final status =
          request.url.host == 'musicbrainz.org' ? musicbrainz : discogs;
      return http.Response(_empty, status);
    }),
  );
}

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: 'DISCOGS_TOKEN=test'));

  test('catalogues joignables et vides : introuvable', () async {
    final album = await _withCatalogs(
      () => MediaCatalogService.lookupByCodeOrCatno('602547288240'),
    );
    expect(album, isNull);
  });

  test('Discogs en 429 : signalé saturé, pas « introuvable »', () async {
    await expectLater(
      _withCatalogs(
        () => MediaCatalogService.lookupByCodeOrCatno('602547288241'),
        discogs: 429,
      ),
      throwsA(
        isA<CatalogUnavailableException>()
            .having((e) => e.busy, 'busy', isTrue)
            .having((e) => e.catalog, 'catalog', 'Discogs'),
      ),
    );
  });

  test('MusicBrainz en panne et rien chez Discogs : indisponible', () async {
    await expectLater(
      _withCatalogs(
        () => MediaCatalogService.lookupByCodeOrCatno('602547288242'),
        musicbrainz: 500,
      ),
      throwsA(
        isA<CatalogUnavailableException>()
            .having((e) => e.catalog, 'catalog', 'MusicBrainz'),
      ),
    );
  });

  test('Web : relais Supabase, sauf avec un token personnel', () {
    final url = Uri.https('api.discogs.com', '/database/search', {'q': 'a'});
    final direct =
        DiscogsService.requestUriFor(url, web: true, token: true);
    final proxied =
        DiscogsService.requestUriFor(url, web: true, token: false);
    expect(direct.host, 'api.discogs.com');
    expect(proxied.path, endsWith('/functions/v1/discogs-api'));
    expect(proxied.queryParameters['url'], url.toString());
  });

  test('token personnel envoyé puis effaçable', () async {
    SharedPreferences.setMockInitialValues({});
    await DiscogsTokenStore.save('  perso  ');
    addTearDown(DiscogsTokenStore.clear);
    String? sent;
    await http.runWithClient(
      () => DiscogsService.verifyToken(DiscogsTokenStore.token!),
      () => MockClient((request) async {
        sent = request.headers['Authorization'];
        return http.Response('{"username":"moi"}', 200);
      }),
    );
    expect(sent, 'Discogs token=perso');
    await DiscogsTokenStore.clear();
    expect(DiscogsTokenStore.hasToken, isFalse);
  });

  testWidgets('message d\'échec lisible en 360×800, réessai en un tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var retries = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BarcodeLookupNotice(
            code: '602547288240',
            issue: 'Discogs est saturé pour le moment.',
            onRetry: () => retries++,
            onClose: () {},
            onAddToken: () {},
          ),
        ),
      ),
    );

    expect(find.text('602547288240'), findsOneWidget);
    expect(find.textContaining('saturé'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });
}
