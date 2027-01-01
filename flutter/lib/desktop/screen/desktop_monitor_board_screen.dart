import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/monitor_board_page.dart';

class DesktopMonitorBoardScreen extends StatelessWidget {
  final Map<String, dynamic> params;

  const DesktopMonitorBoardScreen({Key? key, required this.params})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: MonitorBoardPage(params: params),
    );
  }
}
