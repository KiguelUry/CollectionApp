import '../models/book_volume.dart';
import '../widgets/loan_item_dialog.dart';

/// Écriture de prêt injectable (LoanService en prod, fake en test).
abstract class BookLoanWriter {
  Future<void> lendToFriend({
    required String itemId,
    required String profileId,
    required String displayName,
  });

  Future<void> lendToExternal({
    required String itemId,
    required String name,
  });

  Future<void> returnItem(String itemId);
}

bool bookSlotIsLendable(BookVolumeSlot slot) {
  final item = slot.item;
  if (item == null) return false;
  if (item.isWishlist || item.isSold) return false;
  if (item.id.startsWith('local-')) return false;
  return true;
}

List<BookVolumeSlot> lendableOwnedSlots(Iterable<BookVolumeSlot> slots) =>
    slots.where(bookSlotIsLendable).toList();

List<BookVolumeSlot> slotsInVolumeRange(
  Iterable<BookVolumeSlot> slots, {
  required int fromVolume,
  required int toVolume,
}) {
  final lo = fromVolume <= toVolume ? fromVolume : toVolume;
  final hi = fromVolume <= toVolume ? toVolume : fromVolume;
  return [
    for (final slot in slots)
      if (bookSlotIsLendable(slot) &&
          slot.volume.volumeNumber.round() >= lo &&
          slot.volume.volumeNumber.round() <= hi)
        slot,
  ];
}

Future<int> lendBookSlots({
  required Iterable<BookVolumeSlot> slots,
  required LoanDialogResult target,
  required BookLoanWriter writer,
}) async {
  var n = 0;
  for (final slot in lendableOwnedSlots(slots)) {
    final id = slot.item!.id;
    if (target.profileId != null && target.displayName != null) {
      await writer.lendToFriend(
        itemId: id,
        profileId: target.profileId!,
        displayName: target.displayName!,
      );
    } else {
      final name = target.externalName?.trim() ?? '';
      if (name.isEmpty) continue;
      await writer.lendToExternal(itemId: id, name: name);
    }
    n += 1;
  }
  return n;
}

Future<int> returnBookSlots({
  required Iterable<BookVolumeSlot> slots,
  required BookLoanWriter writer,
}) async {
  var n = 0;
  for (final slot in slots) {
    final item = slot.item;
    if (item == null || !item.isOnLoan) continue;
    await writer.returnItem(item.id);
    n += 1;
  }
  return n;
}
