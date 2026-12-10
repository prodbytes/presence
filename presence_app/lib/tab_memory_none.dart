import 'tab_memory.dart';

/// Apps don't refresh: they always open on the start tab (the camera).
class PlatformTabMemory implements TabMemory {
  @override
  String? read() => null;

  @override
  void write(String tab) {}
}
