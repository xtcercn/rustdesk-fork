import 'package:flutter_hbb/desktop/monitor/monitor_board.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('monitor board keeps four glance slots at 5 FPS', () {
    expect(kMonitorBoardSlots, 4);
    expect(kMonitorBoardFps, 5);
    expect(kMonitorBoardFps, inInclusiveRange(1, 5));
  });

  test('monitor board rejects a duplicate or fifth peer', () {
    final slots = <String?>['123456789', null, null, null];
    expect(monitorSlotForPeer(slots, '123 456 789'), isNull);
    expect(monitorSlotForPeer(slots, '222222222'), 1);
    expect(
      monitorSlotForPeer(<String?>['1', '2', '3', '4'], '555555555'),
      isNull,
    );
    expect(monitorSlotForPeer(slots, '   '), isNull);
  });
}
