import 'device_performance.dart';

/// Windows users who choose reduced effects keep manual carousel navigation.
bool suppressHomeCarouselAutoScroll({required bool isWindows, required VisualEffectsSetting effects}) =>
    isWindows && effects == VisualEffectsSetting.reduced;
