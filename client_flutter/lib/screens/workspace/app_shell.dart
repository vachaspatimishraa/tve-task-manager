import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/brand_widgets.dart';
import '../../widgets/task_form_dialog.dart';
import 'audit_log_screen.dart';
import 'dashboard_screen.dart';
import 'super_admin_users_screen.dart';
import 'task_detail_screen.dart';
import 'tasks_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = context.read<AppState>();
    state.notificationAlerts.onNotificationTapped = _handleNotificationTap;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState appLifecycleState) {
    if (appLifecycleState == AppLifecycleState.resumed && mounted) {
      context.read<AppState>().pollNotificationsNow();
    }
  }

  void _handleNotificationTap(int? taskId) {
    if (!mounted || taskId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: taskId)),
    );
  }

  void _showNotificationsSheet() {
    final p = context.palette;
    final state = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => state.markAllNotificationsRead(),
                  child: const Text('Mark All Read'),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: state.notifications.isEmpty
                  ? const Center(child: Text('No notifications yet.'))
                  : ListView.builder(
                      itemCount: state.notifications.length,
                      itemBuilder: (_, i) {
                        final n = state.notifications[i];
                        return ListTile(
                          leading: Icon(
                            n.isRead ? Icons.notifications_none : Icons.notifications_active,
                            color: n.isRead ? p.textMuted : p.primaryContrast,
                          ),
                          title: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(n.message),
                          onTap: () async {
                            if (!n.isRead) {
                              await state.markNotificationRead(n.id);
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (n.taskId != null && mounted) {
                              _handleNotificationTap(n.taskId);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) ...[
                NoticeBanner(message: error!, isError: true),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: currentCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current Password'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password (min 6 chars)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await context.read<AppState>().changePassword(
                    currentPassword: currentCtrl.text,
                    newPassword: newCtrl.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setDialogState(() => error = e.toString());
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();
    final user = state.currentUser!;
    final useRail = context.useNavigationRail;
    final extendedRail = context.useExtendedRail;
    final ultraCompact = context.isUltraCompact;
    final shortHeight = context.isShortHeight;

    final pages = <Widget>[
      DashboardScreen(onNavigateTasks: () => setState(() => _selectedIndex = 1)),
      const TasksScreen(),
      if (user.isSuperAdmin) const SuperAdminUsersScreen(),
      if (user.isSuperAdmin) const AuditLogScreen(),
    ];

    final navItems = <({IconData icon, String label})>[
      (icon: Icons.dashboard_outlined, label: ultraCompact ? 'Home' : 'Dashboard'),
      (icon: Icons.task_alt_outlined, label: ultraCompact ? 'Tasks' : (user.isWorker ? 'My Tasks' : 'Tasks')),
      if (user.isSuperAdmin) (icon: Icons.manage_accounts_outlined, label: ultraCompact ? 'Users' : 'Users & Perms'),
      if (user.isSuperAdmin) (icon: Icons.history_edu_outlined, label: ultraCompact ? 'Audit' : 'Audit & Cats'),
    ];

    final safeIndex = _selectedIndex < pages.length ? _selectedIndex : 0;
    final effectiveBrightness = Theme.of(context).brightness;
    final isDark = effectiveBrightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: ultraCompact ? 8 : null,
        title: VinayBrandLogo(onHeader: true, size: ultraCompact ? 26 : 34),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: _showNotificationsSheet,
            icon: Badge(
              isLabelVisible: state.unreadNotifications > 0,
              label: Text('${state.unreadNotifications}'),
              backgroundColor: p.primary,
              textColor: Colors.white,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.account_circle, color: p.primaryContrast),
            onSelected: (val) {
              if (val == 'toggle_theme') state.toggleLightDark(effectiveBrightness);
              if (val == 'theme_system') state.setThemeMode(ThemeMode.system);
              if (val == 'password') _showChangePasswordDialog();
              if (val == 'logout') state.logout();
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(user.email, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'toggle_theme',
                child: Row(
                  children: [
                    Icon(
                      isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                      size: 18,
                      color: p.primaryContrast,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (state.themeMode != ThemeMode.system)
                PopupMenuItem(
                  value: 'theme_system',
                  child: Row(
                    children: [
                      Icon(Icons.brightness_auto_outlined, size: 18, color: p.textMuted),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Use System Theme',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              const PopupMenuItem(value: 'password', child: Text('Change Password')),
              const PopupMenuItem(value: 'logout', child: Text('Sign Out')),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: (!useRail && user.effectiveCanAddTask)
          ? (shortHeight || ultraCompact
              ? FloatingActionButton.small(
                  tooltip: 'Add Task',
                  onPressed: () async {
                    await showDialog<bool>(
                      context: context,
                      builder: (_) => const TaskFormDialog(),
                    );
                  },
                  child: const Icon(Icons.add),
                )
              : FloatingActionButton.extended(
                  onPressed: () async {
                    await showDialog<bool>(
                      context: context,
                      builder: (_) => const TaskFormDialog(),
                    );
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add Task'),
                ))
          : null,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              height: shortHeight ? 58 : null,
              selectedIndex: safeIndex,
              backgroundColor: p.surface,
              indicatorColor: p.primaryWash,
              labelBehavior: context.screenWidth < 300
                  ? NavigationDestinationLabelBehavior.onlyShowSelected
                  : NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: navItems
                  .map((item) => NavigationDestination(icon: Icon(item.icon), label: item.label))
                  .toList(),
            ),
      body: SafeArea(
        top: false,
        bottom: !useRail,
        child: useRail
            ? Row(
                children: [
                  LayoutBuilder(
                    builder: (context, railConstraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: railConstraints.maxHeight),
                        child: IntrinsicHeight(
                          child: NavigationRail(
                            extended: extendedRail,
                            minExtendedWidth: 210,
                            selectedIndex: safeIndex,
                            backgroundColor: p.headerBg,
                            indicatorColor: p.primary,
                            selectedIconTheme: const IconThemeData(color: Colors.white),
                            unselectedIconTheme: IconThemeData(color: p.onHeaderMuted),
                            selectedLabelTextStyle: TextStyle(
                              color: p.primaryContrast,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                            unselectedLabelTextStyle: TextStyle(
                              color: p.onHeaderMuted,
                              fontSize: 12.5,
                            ),
                            labelType: extendedRail
                                ? NavigationRailLabelType.none
                                : NavigationRailLabelType.all,
                            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                            destinations: navItems
                                .map((item) => NavigationRailDestination(
                                      icon: Icon(item.icon),
                                      label: Text(item.label),
                                    ))
                                .toList(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: p.border),
                  Expanded(child: ResponsiveCenter(child: pages[safeIndex])),
                ],
              )
            : pages[safeIndex],
      ),
    );
  }
}
