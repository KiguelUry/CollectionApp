import 'package:collection_app/services/image_edge_color_cache.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fallback is dark, never white', () {
    expect(ImageEdgeColorCache.fallback, const Color(0xFF1A1A1F));
    expect(ImageEdgeColorCache.fallback.computeLuminance(), lessThan(0.2));
  });

  testWidgets('EdgeTintedCoverPad monte sans exception', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 120,
            height: 120,
            child: EdgeTintedCoverPad(
              imageUrl: 'https://example.com/missing-cover.jpg',
              child: ColoredBox(color: Colors.transparent),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(EdgeTintedCoverPad), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
