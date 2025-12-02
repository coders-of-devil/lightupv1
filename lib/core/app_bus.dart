import 'package:flutter/foundation.dart';

class AppBus {
  AppBus._();
  static final AppBus I = AppBus._();

  /// Bump when tables are added/edited/deleted
  final ValueNotifier<int> tablesVersion = ValueNotifier<int>(0);

  /// Bump when sessions change (start/end/paid), optional
  final ValueNotifier<int> sessionsVersion = ValueNotifier<int>(0);
}
