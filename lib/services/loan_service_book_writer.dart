import '../utils/book_series_loan.dart';
import 'loan_service.dart';

class LoanServiceBookWriter implements BookLoanWriter {
  LoanServiceBookWriter([LoanService? loans]) : _loans = loans ?? LoanService();

  final LoanService _loans;

  @override
  Future<void> lendToFriend({
    required String itemId,
    required String profileId,
    required String displayName,
  }) async {
    await _loans.lendToFriend(
      itemId: itemId,
      profileId: profileId,
      displayName: displayName,
    );
  }

  @override
  Future<void> lendToExternal({
    required String itemId,
    required String name,
  }) {
    return _loans.lendToExternal(itemId: itemId, name: name).then((_) {});
  }

  @override
  Future<void> returnItem(String itemId) {
    return _loans.returnItem(itemId).then((_) {});
  }
}
