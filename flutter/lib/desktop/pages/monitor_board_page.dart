import 'dart:async';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/monitor/monitor_board.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/image.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

class MonitorBoardPage extends StatefulWidget {
  final Map<String, dynamic> params;

  const MonitorBoardPage({Key? key, required this.params}) : super(key: key);

  @override
  State<MonitorBoardPage> createState() => _MonitorBoardPageState();
}

class _MonitorBoardPageState extends State<MonitorBoardPage>
    with MultiWindowListener, WindowListener {
  final List<_MonitorSlot> _slots =
      List.generate(kMonitorBoardSlots, (_) => _MonitorSlot());
  String? _dialogPeerId;

  int get _windowId => widget.params['windowId'] as int;

  @override
  void initState() {
    super.initState();
    monitorBoardCloseConnection = _closeFromDialog;
    DesktopMultiWindow.addListener(this);
    windowManager.addListener(this);
    rustDeskWinManager.setMethodHandler(_methodHandler);
    Future.delayed(Duration.zero, () {
      restoreWindowPosition(WindowType.MonitorBoard, windowId: _windowId);
      final id = widget.params['id'];
      if (id is String && id.isNotEmpty) {
        _addPeer(id);
      }
    });
    rustDeskWinManager
        .call(WindowType.Main, kWindowEventShow, {"id": _windowId});
  }

  @override
  void dispose() {
    monitorBoardCloseConnection = null;
    DesktopMultiWindow.removeListener(this);
    windowManager.removeListener(this);
    for (final slot in _slots) {
      slot.disposeSession();
    }
    super.dispose();
  }

  Future<dynamic> _methodHandler(MethodCall call, int fromWindowId) async {
    if (call.method == kWindowEventAddMonitorPeer) {
      final id = call.arguments;
      if (id is String) {
        _addPeer(id);
      }
      return true;
    }
    return null;
  }

  void _closeFromDialog(String? peerId) {
    final target = peerId ?? _dialogPeerId;
    if (target == null) return;
    final index = _slots.indexWhere((slot) => slot.peerId == target);
    if (index >= 0) {
      _clearSlot(index);
    }
  }

  void _addPeer(String rawId, {int? slotIndex}) {
    final slots = _slots.map((slot) => slot.peerId).toList();
    final index = monitorSlotForPeer(slots, rawId, preferredSlot: slotIndex);
    if (index == null) {
      if (monitorBoardHasPeer(slots, rawId)) {
        showToast(translate('Already on the board'));
      }
      return;
    }
    final peerId = normalizeMonitorPeerId(rawId);
    _dialogPeerId = peerId;
    setState(() {
      _slots[index].start(peerId, onChanged: () {
        if (mounted) setState(() {});
      });
    });
  }

  Future<void> _clearSlot(int index) async {
    await _slots[index].disposeSession();
    if (mounted) setState(() {});
  }

  void _resumeSlot(int index) {
    final id = _slots[index].peerId;
    if (id == null) return;
    _dialogPeerId = id;
    setState(() {
      _slots[index].start(id, onChanged: () {
        if (mounted) setState(() {});
      });
    });
  }

  Future<void> _openControl(int index) async {
    final peerId = _slots[index].peerId;
    if (peerId == null) return;
    // A second low-FPS viewer would cap the control session on the same host.
    await _slots[index].pauseForControl();
    if (mounted) setState(() {});
    if (!mounted) return;
    await connect(context, peerId);
  }

  @override
  void onWindowClose() async {
    for (final slot in _slots) {
      await slot.disposeSession();
    }
    if (mounted) setState(() {});
    await saveWindowPosition(WindowType.MonitorBoard, windowId: _windowId);
    final controller = WindowController.fromWindowId(_windowId);
    await controller.hide();
    await rustDeskWinManager
        .call(WindowType.Main, kWindowEventHide, {"id": _windowId});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildTitleBar(context),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Expanded(child: _buildRow(0)),
                const SizedBox(height: 8),
                Expanded(child: _buildRow(2)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTitleBar(BuildContext context) {
    return GestureDetector(
      onPanStart: (_) => startDragging(false),
      child: Container(
        height: 36,
        color: Theme.of(context).colorScheme.background,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                translate('Monitor board'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            IconButton(
              tooltip: translate('Close'),
              icon: const Icon(Icons.close, size: 16),
              onPressed: onWindowClose,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int start) {
    return Row(
      children: [
        Expanded(child: _buildTile(start)),
        const SizedBox(width: 8),
        Expanded(child: _buildTile(start + 1)),
      ],
    );
  }

  Widget _buildTile(int index) {
    final slot = _slots[index];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        color: Colors.black,
      ),
      child: slot.peerId == null
          ? _EmptyMonitorTile(
              onSubmit: (id) => _addPeer(id, slotIndex: index),
            )
          : _ActiveMonitorTile(
              slot: slot,
              onOpenControl: () => _openControl(index),
              onClose: () => _clearSlot(index),
              onResume: () => _resumeSlot(index),
            ),
    );
  }
}

class _MonitorSlot {
  String? peerId;
  FFI? ffi;
  BlockableOverlayState overlayState = BlockableOverlayState();
  String statusKey = 'Connecting...';
  bool pausedForControl = false;
  VoidCallback? onChanged;

  Future<void> start(String id, {required VoidCallback onChanged}) async {
    await disposeSession();
    this.onChanged = onChanged;
    peerId = id;
    pausedForControl = false;
    statusKey = 'Connecting...';
    initSharedStates(id);
    final session = FFI(null);
    ffi = session;
    overlayState = BlockableOverlayState();
    overlayState.applyFfi(session);
    session.imageModel.addCallbackOnFirstImage((_) {
      bind.sessionApplyMonitorGlance(sessionId: session.sessionId);
      session.ffiModel.setViewOnly(id, true);
      statusKey = 'Connected';
      onChanged();
    });
    session.start(id);
    onChanged();
  }

  Future<void> pauseForControl() async {
    pausedForControl = true;
    statusKey = 'Control session opened';
    await _closeFfi();
    onChanged?.call();
  }

  Future<void> disposeSession() async {
    await _closeFfi();
    final id = peerId;
    peerId = null;
    pausedForControl = false;
    statusKey = 'Connecting...';
    if (id != null) {
      removeSharedStates(id);
    }
  }

  Future<void> _closeFfi() async {
    final session = ffi;
    ffi = null;
    if (session == null) return;
    session.dialogManager.dismissAll();
    await session.textureModel.onRemotePageDispose(true);
    await session.close();
  }
}

class _EmptyMonitorTile extends StatefulWidget {
  final ValueChanged<String> onSubmit;

  const _EmptyMonitorTile({required this.onSubmit});

  @override
  State<_EmptyMonitorTile> createState() => _EmptyMonitorTileState();
}

class _EmptyMonitorTileState extends State<_EmptyMonitorTile> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.background,
      child: Center(
        child: SizedBox(
          width: 220,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _controller,
                decoration: InputDecoration(
                  labelText: translate('ID'),
                  isDense: true,
                ),
                onSubmitted: widget.onSubmit,
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => widget.onSubmit(_controller.text),
                child: Text(translate('Connect')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveMonitorTile extends StatelessWidget {
  final _MonitorSlot slot;
  final VoidCallback onOpenControl;
  final VoidCallback onClose;
  final VoidCallback onResume;

  const _ActiveMonitorTile({
    required this.slot,
    required this.onOpenControl,
    required this.onClose,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final ffi = slot.ffi;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStatusBar(context),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenControl,
            child: ffi == null
                ? Center(
                    child: Text(
                      translate(slot.statusKey),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  )
                : IgnorePointer(
                    child: _MonitorImage(ffi: ffi),
                  ),
          ),
        ),
      ],
    );
    if (ffi == null) return body;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ffi.ffiModel),
        ChangeNotifierProvider.value(value: ffi.imageModel),
        ChangeNotifierProvider.value(value: ffi.canvasModel),
      ],
      child: BlockableOverlay(
        state: slot.overlayState,
        underlying: body,
      ),
    );
  }

  Widget _buildStatusBar(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${slot.peerId ?? ''}  ${translate(slot.statusKey)}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (slot.pausedForControl)
            TextButton(
              onPressed: onResume,
              child: Text(translate('Resume monitor')),
            ),
          IconButton(
            tooltip: translate('Close'),
            icon: const Icon(Icons.close, size: 16),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _MonitorImage extends StatelessWidget {
  final FFI ffi;

  const _MonitorImage({required this.ffi});

  @override
  Widget build(BuildContext context) {
    final imageModel = Provider.of<ImageModel>(context);
    final ffiModel = ffi.ffiModel;
    if (ffiModel.pi.isSet.isFalse) {
      return const SizedBox.expand();
    }
    var display = ffiModel.pi.currentDisplay;
    if (display < 0) display = 0;
    ffi.textureModel.updateCurrentDisplay(display);
    final useTexture =
        imageModel.useTextureRender || ffiModel.pi.forceTextureRender;
    final displays = ffiModel.pi.getCurDisplays();
    final shown = display < displays.length ? displays[display] : null;
    final aspect =
        shown != null && shown.height > 0 ? shown.width / shown.height : 16 / 9;
    final Widget frame;
    if (useTexture) {
      final textureId = ffi.textureModel.getTextureId(display);
      frame = Obx(() => textureId.value < 0
          ? const SizedBox.expand()
          : Texture(
              textureId: textureId.value,
              filterQuality: FilterQuality.low,
            ));
    } else if (imageModel.image != null) {
      final image = imageModel.image!;
      frame = CustomPaint(
        painter: ImagePainter(image: image, x: 0, y: 0, scale: 1),
        size: Size(image.width.toDouble(), image.height.toDouble()),
      );
    } else {
      frame = const SizedBox.expand();
    }
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: aspect * 100,
            height: 100,
            child: frame,
          ),
        ),
      ),
    );
  }
}
