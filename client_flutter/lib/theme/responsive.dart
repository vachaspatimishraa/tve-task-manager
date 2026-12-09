import 'package:flutter/material.dart';

/// Device width classes covering phones, tablets/iPad, laptops, and desktop/web monitors.
enum DeviceSize { compact, medium, expanded, large }

/// Shared responsive layout helpers for all screen sizes and aspect ratios.
extension ResponsiveContext on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);
  double get screenWidth => screenSize.width;
  double get screenHeight => screenSize.height;

  DeviceSize get deviceSize {
    final w = screenWidth;
    if (w < 600) return DeviceSize.compact;
    if (w < 960) return DeviceSize.medium;
    if (w < 1280) return DeviceSize.expanded;
    return DeviceSize.large;
  }

  bool get isUltraCompact => screenWidth < 360;
  bool get isCompact => screenWidth < 600;
  bool get isMedium => screenWidth >= 600 && screenWidth < 960;
  bool get isExpandedOrLarger => screenWidth >= 960;
  bool get isLarge => screenWidth >= 1280;
  bool get isShortHeight => screenHeight < 460;

  /// Use bottom NavigationBar on compact phones/1-4 or 1-7 splits and NavigationRail on tablets/desktops.
  bool get useNavigationRail => screenWidth >= 680;

  /// Extend NavigationRail labels alongside icons on wide laptops, desktops, and web.
  bool get useExtendedRail => screenWidth >= 1180;

  EdgeInsets get pagePadding => EdgeInsets.all(isUltraCompact ? 10 : (isCompact ? 14 : 20));
}

/// Constrains wide desktop/web content to a readable max width and centers it.
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 1360,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
