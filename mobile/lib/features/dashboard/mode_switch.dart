import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/inaivu/inaivu_kit.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';

/// The "Find work / Hire workers" switch that sits under the header on
/// every home screen - bound to [appModeProvider]. Switching modes never
/// calls the backend or checks auth state; see `app_mode_controller.dart`.
class ModeSwitch extends ConsumerWidget {
  const ModeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    return SegmentedPills(
      labels: const ['Find work', 'Hire workers'],
      icons: const [Icons.handyman_outlined, Icons.work_outline_rounded],
      selectedIndex: mode.isWorker ? 0 : 1,
      onChanged: (index) => ref.read(appModeProvider.notifier).setMode(index == 0 ? AppMode.worker : AppMode.business),
    );
  }
}
