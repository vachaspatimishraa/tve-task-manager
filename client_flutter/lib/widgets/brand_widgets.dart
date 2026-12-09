import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class VinayBrandLogo extends StatelessWidget {
  final bool onHeader;
  final double size;

  const VinayBrandLogo({
    super.key,
    this.onHeader = false,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final titleColor = onHeader ? p.onHeader : p.textPrimary;
    final subColor = p.primaryContrast;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.24),
          child: Image.asset(
            'assets/images/tve_logo.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: p.primary,
                borderRadius: BorderRadius.circular(size * 0.24),
              ),
              alignment: Alignment.center,
              child: Text(
                'TVE',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.34,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'TVE',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                'Task Manager',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: subColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final Color? borderColor;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
    this.borderColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RoleBadge extends StatelessWidget {
  final String role;
  const RoleBadge({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    switch (role) {
      case 'super_admin':
        return StatusPill(
          label: 'SUPER ADMIN',
          bg: p.primary,
          fg: Colors.white,
          icon: Icons.verified_user_rounded,
        );
      case 'admin':
        return StatusPill(
          label: 'ADMIN',
          bg: p.primaryWash,
          fg: p.primaryTextOnWash,
          borderColor: p.primary,
          icon: Icons.admin_panel_settings_rounded,
        );
      default:
        return StatusPill(
          label: 'USER',
          bg: p.surfaceMuted,
          fg: p.textMuted,
          icon: Icons.person_rounded,
        );
    }
  }
}

class PriorityBadge extends StatelessWidget {
  final String priority;
  const PriorityBadge({super.key, required this.priority});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    switch (priority.toLowerCase()) {
      case 'urgent':
        return StatusPill(
          label: 'URGENT',
          bg: p.primary,
          fg: Colors.white,
          icon: Icons.priority_high_rounded,
        );
      case 'high':
        return StatusPill(
          label: 'HIGH',
          bg: p.primaryWash,
          fg: p.primaryTextOnWash,
          borderColor: p.primaryContrast,
          icon: Icons.arrow_upward_rounded,
        );
      case 'low':
        return StatusPill(
          label: 'LOW',
          bg: p.surfaceMuted,
          fg: p.textMuted,
        );
      default:
        return StatusPill(
          label: 'MEDIUM',
          bg: p.surfaceMuted,
          fg: p.textPrimary,
          borderColor: p.border,
        );
    }
  }
}

class TaskStatusBadge extends StatelessWidget {
  final String status;
  const TaskStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    switch (status) {
      case 'completed':
        return StatusPill(
          label: 'Completed',
          bg: p.primaryWash,
          fg: p.primaryTextOnWash,
          icon: Icons.check_circle_rounded,
        );
      case 'in_progress':
        return StatusPill(
          label: 'In Progress',
          bg: p.surface,
          fg: p.primaryContrast,
          borderColor: p.primaryContrast,
          icon: Icons.timelapse_rounded,
        );
      default:
        return StatusPill(
          label: 'Pending',
          bg: p.surfaceMuted,
          fg: p.textPrimary,
          icon: Icons.schedule_rounded,
        );
    }
  }
}

/// Banner for inline error and status notices.
class NoticeBanner extends StatelessWidget {
  final String message;
  final bool isError;

  const NoticeBanner({
    super.key,
    required this.message,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError ? p.surfaceMuted : p.primaryWash,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: p.primaryContrast,
          width: isError ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            size: 18,
            color: p.primaryContrast,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError ? p.textPrimary : p.primaryTextOnWash,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
