import 'package:collection_app/services/boardgame_shelf_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('purgeGhostIds no-op si fetch collection non confirmé', () async {
    SharedPreferences.setMockInitialValues({});
    final result = await BoardgameShelfSyncService.instance.purgeGhostIds(
      validBoardgameIds: const {},
      collectionFetchSucceeded: false,
    );
    expect(result, isNull);
  });
}
