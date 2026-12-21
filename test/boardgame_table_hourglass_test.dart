import 'package:collection_app/widgets/boardgame_table_hourglass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  HourglassPainter painterOf(WidgetTester tester) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(BoardgameTableHourglass),
        matching: find.byType(CustomPaint),
      ).first,
    );
    return paint.painter! as HourglassPainter;
  }

  testWidgets('sablier au repos : sable en bas, puis écoulement après le tap',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: BoardgameTableHourglass(
              size: 52,
              enableBreak: false,
              soundEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final idle = painterOf(tester);
    expect(idle.sandTop, 0);
    expect(idle.sandBottom, 1);
    expect(idle.running, isFalse);

    await tester.tap(find.byType(BoardgameTableHourglass));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 50));

    final started = painterOf(tester);
    expect(started.running, isTrue);
    expect(started.sandTop, greaterThan(0.9));
    expect(started.sandBottom, lessThan(0.1));

    await tester.pump(const Duration(seconds: 12));
    final later = painterOf(tester);
    expect(later.sandTop, lessThan(started.sandTop - 0.1));
    expect(later.sandBottom, greaterThan(started.sandBottom + 0.1));
    expect(later.fall, isNot(started.fall));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
