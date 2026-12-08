import 'package:inaivu_mobile/features/dashboard/app_mode.dart';
import 'package:inaivu_mobile/features/dashboard/app_mode_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Step 9/13 (item 8) - Worker/Business mode switching. Deliberately does
/// NOT touch the network or Firebase at all - proving exactly Step 9's
/// point that this is pure UI state, nothing more.
void main() {
  test('defaults to Worker mode', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(appModeProvider), AppMode.worker);
  });

  test('setMode switches to Business mode', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(appModeProvider.notifier).setMode(AppMode.business);

    expect(container.read(appModeProvider), AppMode.business);
  });

  test('toggle flips between modes', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(appModeProvider.notifier);

    expect(container.read(appModeProvider), AppMode.worker);
    controller.toggle();
    expect(container.read(appModeProvider), AppMode.business);
    controller.toggle();
    expect(container.read(appModeProvider), AppMode.worker);
  });
}
