import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/brand_widgets.dart';
import '../../widgets/task_form_dialog.dart';
import 'task_detail_screen.dart';

class DashboardScreen extends StatelessWidget {
  final VoidCallback onNavigateTasks;

  const DashboardScreen({super.key, required this.onNavigateTasks});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();
    final user = state.currentUser!;
    final stats = state.stats;

    final urgentTasks = state.tasks
        .where((t) => !t.isCompleted && (t.deadlineState == 'overdue' || t.priority == 'urgent'))
        .take(5)
        .toList();

    return RefreshIndicator(
      onRefresh: state.refreshWorkspace,
      child: ListView(
        padding: context.pagePadding,
        children: [
          Container(
            padding: EdgeInsets.all(context.isCompact ? 16 : 22),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.primary, width: 1.4),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 14,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        RoleBadge(role: user.role),
                        if (user.isAdmin) ...[
                          StatusPill(
                            label: 'Add: ${user.canAddTask ? "ON" : "OFF"}',
                            bg: user.canAddTask ? p.primaryWash : p.surfaceMuted,
                            fg: user.canAddTask ? p.primaryTextOnWash : p.textMuted,
                          ),
                          StatusPill(
                            label: 'Assign: ${user.canAssignTask ? "ON" : "OFF"}',
                            bg: user.canAssignTask ? p.primaryWash : p.surfaceMuted,
                            fg: user.canAssignTask ? p.primaryTextOnWash : p.textMuted,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Welcome back, ${user.name}',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: context.isCompact ? 18 : 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.isSuperAdmin
                          ? 'Full visibility across all Vinay Enterprises users, tasks, permissions, and Trash.'
                          : user.isAdmin
                              ? 'Manage Vinay Enterprises operations according to your granted permissions.'
                              : 'Review your assigned tasks, download attached docs, and mark completed work.',
                      style: TextStyle(color: p.primaryContrast, fontSize: 13),
                    ),
                  ],
                ),
                if (user.effectiveCanAddTask)
                  ElevatedButton.icon(
                    onPressed: () async {
                      await showDialog<bool>(
                        context: context,
                        builder: (_) => const TaskFormDialog(),
                      );
                    },
                    icon: const Icon(Icons.add_task),
                    label: const Text('New Task'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final cols = w >= 980
                  ? 4
                  : w >= 620
                      ? 3
                      : w >= 320
                          ? 2
                          : 1;
              final cards = <Widget>[
                _KpiCard(
                  label: 'Total Tasks',
                  value: stats.total,
                  icon: Icons.assignment_outlined,
                  highlightPrimary: false,
                  onTap: () {
                    state.applyDashboardFilter();
                    onNavigateTasks();
                  },
                ),
                _KpiCard(
                  label: 'Pending',
                  value: stats.pending,
                  icon: Icons.schedule_outlined,
                  highlightPrimary: false,
                  onTap: () {
                    state.applyDashboardFilter(status: 'pending');
                    onNavigateTasks();
                  },
                ),
                _KpiCard(
                  label: 'In Progress',
                  value: stats.inProgress,
                  icon: Icons.timelapse_outlined,
                  highlightPrimary: true,
                  onTap: () {
                    state.applyDashboardFilter(status: 'in_progress');
                    onNavigateTasks();
                  },
                ),
                _KpiCard(
                  label: 'Completed',
                  value: stats.completed,
                  icon: Icons.check_circle_outline,
                  highlightPrimary: true,
                  onTap: () {
                    state.applyDashboardFilter(status: 'completed');
                    onNavigateTasks();
                  },
                ),
                _KpiCard(
                  label: 'Overdue',
                  value: stats.overdue,
                  icon: Icons.warning_amber_rounded,
                  highlightStrong: stats.overdue > 0,
                  onTap: () {
                    state.applyDashboardFilter(overdueOnly: true);
                    onNavigateTasks();
                  },
                ),
                _KpiCard(
                  label: 'Due Today',
                  value: stats.dueToday,
                  icon: Icons.today_outlined,
                  highlightPrimary: true,
                  onTap: () {
                    state.applyDashboardFilter(dueTodayOnly: true);
                    onNavigateTasks();
                  },
                ),
                if (!user.isWorker)
                  _KpiCard(
                    label: 'Unassigned',
                    value: stats.unassigned,
                    icon: Icons.person_off_outlined,
                    highlightPrimary: false,
                    onTap: () {
                      state.applyDashboardFilter(unassignedOnly: true);
                      onNavigateTasks();
                    },
                  ),
                if (user.isSuperAdmin)
                  _KpiCard(
                    label: 'In Trash',
                    value: stats.trashed,
                    icon: Icons.delete_outline,
                    highlightPrimary: false,
                    onTap: () {
                      state.applyDashboardFilter(trash: true);
                      onNavigateTasks();
                    },
                  ),
              ];

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: cards.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 104,
                ),
                itemBuilder: (_, index) => cards[index],
              );
            },
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide = constraints.maxWidth >= 820;
              final urgentPanel = _SectionCard(
                title: 'Urgent & Overdue Focus',
                actionLabel: 'View All Tasks',
                onAction: onNavigateTasks,
                child: urgentTasks.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'No overdue or urgent tasks right now.',
                          style: TextStyle(color: p.textMuted),
                        ),
                      )
                    : Column(
                        children: urgentTasks.map((t) => _UrgentRow(task: t)).toList(),
                      ),
              );

              final categoryPanel = _SectionCard(
                title: 'Category Breakdown',
                child: stats.byCategory.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text('No category data yet.', style: TextStyle(color: p.textMuted)),
                      )
                    : Column(
                        children: stats.byCategory.map((c) {
                          final total = (c['total'] as num?)?.toInt() ?? 0;
                          final completed = (c['completed'] as num?)?.toInt() ?? 0;
                          final ratio = total == 0 ? 0.0 : completed / total;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        c['categoryName']?.toString() ?? '',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$completed / $total done',
                                      style: TextStyle(color: p.textMuted, fontSize: 12),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  borderRadius: BorderRadius.circular(6),
                                  backgroundColor: p.surfaceMuted,
                                  color: p.primaryContrast,
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              );

              if (sideBySide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: urgentPanel),
                    const SizedBox(width: 16),
                    Expanded(flex: 4, child: categoryPanel),
                  ],
                );
              }
              return Column(
                children: [
                  urgentPanel,
                  const SizedBox(height: 16),
                  categoryPanel,
                ],
              );
            },
          ),
          if (!user.isWorker && stats.byAssignee.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionCard(
              title: 'Employee Workload Overview',
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final cols = w >= 900 ? 3 : (w >= 520 ? 2 : 1);
                  final itemWidth = (w - (cols - 1) * 12) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: stats.byAssignee.map((a) {
                      return SizedBox(
                        width: itemWidth,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.canvas,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a['name']?.toString() ?? '',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                a['department']?.toString() ?? '',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: p.textMuted),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Total: ${a['total']} • Done: ${a['completed']} • Overdue: ${a['overdue']}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final bool highlightPrimary;
  final bool highlightStrong;
  final VoidCallback onTap;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.highlightPrimary = false,
    this.highlightStrong = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = highlightPrimary ? p.primaryContrast : p.textPrimary;
    final boxBg = highlightStrong
        ? p.strongFill
        : highlightPrimary
            ? p.primaryWash
            : p.surfaceMuted;
    final boxIcon = highlightStrong ? p.onStrongFill : accent;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: boxBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: boxIcon, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 16, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.actionLabel,
    this.onAction,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  TextButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ),
            const Divider(height: 20),
            child,
          ],
        ),
      ),
    );
  }
}

class _UrgentRow extends StatelessWidget {
  final TaskItem task;
  const _UrgentRow({required this.task});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(task.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      subtitle: Text(
        '${task.categoryName} • Due ${task.dueDate} ${task.dueTime} • ${task.assigneeName ?? "Unassigned"}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: PriorityBadge(priority: task.priority),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: task.id)),
      ),
    );
  }
}
