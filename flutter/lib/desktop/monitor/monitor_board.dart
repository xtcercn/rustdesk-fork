/// Four glance tiles. The client auto-FPS path treats a custom FPS below 5 as 30,
/// and the Flutter custom slider minimum is also 5, so each tile requests 5 FPS.
const int kMonitorBoardSlots = 4;
const int kMonitorBoardFps = 5;

/// Set by the monitor board window so password-dialog cancel can close one tile.
void Function(String? peerId)? monitorBoardCloseConnection;

String normalizeMonitorPeerId(String id) => id.replaceAll(' ', '');

int? firstEmptyMonitorSlot(List<String?> slots) {
  for (var i = 0; i < slots.length; i++) {
    if (slots[i] == null) return i;
  }
  return null;
}

bool monitorBoardHasPeer(List<String?> slots, String id) {
  final peerId = normalizeMonitorPeerId(id);
  return peerId.isNotEmpty && slots.contains(peerId);
}

/// Returns the slot index to use, or null when the id is empty, duplicated, or the board is full.
int? monitorSlotForPeer(List<String?> slots, String id, {int? preferredSlot}) {
  final peerId = normalizeMonitorPeerId(id);
  if (peerId.isEmpty || slots.length != kMonitorBoardSlots) return null;
  if (monitorBoardHasPeer(slots, peerId)) return null;
  if (preferredSlot != null &&
      preferredSlot >= 0 &&
      preferredSlot < slots.length &&
      slots[preferredSlot] == null) {
    return preferredSlot;
  }
  return firstEmptyMonitorSlot(slots);
}
