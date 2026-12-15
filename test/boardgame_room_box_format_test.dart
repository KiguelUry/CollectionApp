import 'package:collection_app/widgets/boardgame_room_box_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BoxFormat auto-detect pouch / small / big / standard', () {
    expect(
      BoxFormatStore.detect(
        title: 'Promo Pack Extra',
        isExpansion: false,
        playingTime: 30,
      ),
      BoxFormat.pouch,
    );
    expect(
      BoxFormatStore.detect(
        title: 'Sea Salt & Paper',
        isExpansion: false,
        playingTime: 30,
      ),
      BoxFormat.small,
    );
    expect(
      BoxFormatStore.detect(
        title: 'Gloomhaven',
        isExpansion: false,
        playingTime: 120,
      ),
      BoxFormat.bigBox,
    );
    expect(
      BoxFormatStore.detect(
        title: '7 Wonders',
        isExpansion: false,
        playingTime: 40,
      ),
      BoxFormat.standard,
    );
  });

  test('spineFlex bigBox thicker than pouch', () {
    expect(BoxFormat.bigBox.spineFlex, greaterThan(BoxFormat.pouch.spineFlex));
    expect(BoxFormat.small.spineFlex, lessThan(BoxFormat.standard.spineFlex));
  });
}
