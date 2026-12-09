import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../../services/platform_file.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/assignee_hybrid_dropdown.dart';
import '../../widgets/brand_widgets.dart';
import '../../widgets/task_form_dialog.dart';
import 'task_detail_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportCsv(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final csv = await context.read<AppState>().api.getText('/api/tasks/export/csv');
      final saved = await saveAndOpenBytes(
        'tve_tasks.csv',
        utf8.encode(csv),
        mimeType: 'text/csv',
      );
      messenger.showSnackBar(SnackBar(content: Text('Exported CSV to $saved')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _quickAssign(TaskItem task) async {
    final state = context.read<AppState>();
    final result = await showAssignTaskDialog(
      context: context,
      assignees: state.assignees,
      initialAssigneeId: task.assignedTo,
      taskTitle: task.title,
    );
    if (result.confirmed && mounted) {
      await state.assignTask(task.id, result.assigneeId);
    }
  }

  Future<void> _confirmDelete(TaskItem task, {bool permanent = false}) async {
    final p = context.palette;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(permanent ? 'Purge Task Permanently?' : 'Delete Task?'),
        content: Text(
          permanent
              ? 'This permanently removes "${task.title}" and its attachments.'
              : 'Move "${task.title}" to Trash? Super Admin can restore it later.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.strongFill,
              foregroundColor: p.onStrongFill,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(permanent ? 'Purge Forever' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<AppState>().deleteTask(task.id, permanent: permanent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();
    final user = state.currentUser!;
    final items = (state.showingTrash && user.isSuperAdmin) ? state.trashTasks : state.tasks;

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            context.isCompact ? 14 : 20,
            14,
            context.isCompact ? 14 : 20,
            12,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final compact = maxW < 600;
              final dropdownWidth = maxW < 340 ? maxW : (compact ? (maxW - 8) / 2 : 175.0);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: compact ? maxW : 300,
                        child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Search tasks, categories...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  state.searchQuery = '';
                                  state.fetchTasks();
                                },
                              )
                            : null,
                      ),
                      onChanged: (v) {
                        state.searchQuery = v;
                        state.fetchTasks();
                      },
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (user.isSuperAdmin)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SegmentedButton<bool>(
                            segments: [
                              const ButtonSegment(value: false, label: Text('Active')),
                              ButtonSegment(
                                value: true,
                                label: Text('Trash (${state.trashTasks.length})'),
                              ),
                            ],
                            selected: {state.showingTrash},
                            onSelectionChanged: (s) => state.setShowingTrash(s.first),
                          ),
                        ),
                      if (!user.isWorker && !state.showingTrash)
                        OutlinedButton.icon(
                          onPressed: () => _exportCsv(context),
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Export CSV'),
                        ),
                      if (user.effectiveCanAddTask && !state.showingTrash)
                        ElevatedButton.icon(
                          onPressed: () async {
                            await showDialog<bool>(
                              context: context,
                              builder: (_) => const TaskFormDialog(),
                            );
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Add Task'),
                        ),
                    ],
                  ),
                ],
              ),
              if (!state.showingTrash) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: dropdownWidth,
                      child: DropdownButtonFormField<String?>(
                          initialValue: state.filterPriority,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Priority'),
                          items: const [
                            DropdownMenuItem(
                              value: null,
                              child: Text('All Priorities', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                            DropdownMenuItem(value: 'high', child: Text('High')),
                            DropdownMenuItem(value: 'medium', child: Text('Medium')),
                            DropdownMenuItem(value: 'low', child: Text('Low')),
                          ],
                          onChanged: (v) {
                            state.filterPriority = v;
                            state.fetchTasks();
                          },
                        ),
                      ),
                      SizedBox(
                        width: dropdownWidth,
                        child: DropdownButtonFormField<String?>(
                          initialValue: state.filterStatus,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Status'),
                          items: const [
                            DropdownMenuItem(
                              value: null,
                              child: Text('All Statuses', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(value: 'pending', child: Text('Pending')),
                            DropdownMenuItem(value: 'in_progress', child: Text('In Progress')),
                            DropdownMenuItem(value: 'completed', child: Text('Completed')),
                          ],
                          onChanged: (v) {
                            state.filterStatus = v;
                            state.fetchTasks();
                          },
                        ),
                      ),
                      SizedBox(
                        width: compact ? maxW : 195,
                        child: DropdownButtonFormField<String?>(
                          initialValue: state.categories.any((c) => c.name == state.filterCategory)
                              ? state.filterCategory
                              : null,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Category'),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('All Categories', overflow: TextOverflow.ellipsis),
                            ),
                            ...state.categories.map(
                              (c) => DropdownMenuItem(
                                value: c.name,
                                child: Text(c.name, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            state.filterCategory = v;
                            state.fetchTasks();
                          },
                        ),
                      ),
                      FilterChip(
                        label: const Text('Overdue'),
                        selected: state.filterOverdueOnly,
                        onSelected: (v) {
                          state.filterOverdueOnly = v;
                          state.fetchTasks();
                        },
                      ),
                      FilterChip(
                        label: const Text('Due Today'),
                        selected: state.filterDueTodayOnly,
                        onSelected: (v) {
                          state.filterDueTodayOnly = v;
                          state.fetchTasks();
                        },
                      ),
                      if (!user.isWorker)
                        FilterChip(
                          label: const Text('Unassigned'),
                          selected: state.filterUnassignedOnly,
                          onSelected: (v) {
                            state.filterUnassignedOnly = v;
                            state.fetchTasks();
                          },
                        ),
                      if (state.filterStatus != null ||
                          state.filterPriority != null ||
                          state.filterCategory != null ||
                          state.filterOverdueOnly ||
                          state.filterDueTodayOnly ||
                          state.filterUnassignedOnly)
                        TextButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            state.clearFilters();
                            state.fetchTasks();
                          },
                          child: const Text('Clear Filters'),
                        ),
                  ],
                ),
              ],
            ],
          );
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refreshWorkspace,
            child: items.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Column(
                          children: [
                            Icon(Icons.task_alt, size: 48, color: p.textMuted),
                            const SizedBox(height: 10),
                            Text(
                              state.showingTrash ? 'Trash is empty.' : 'No tasks match your filters.',
                              style: TextStyle(color: p.textMuted, fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: context.pagePadding,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final t = items[index];
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: t.id)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    PriorityBadge(priority: t.priority),
                                    TaskStatusBadge(status: t.status),
                                    StatusPill(
                                      label: t.categoryName,
                                      bg: p.surfaceMuted,
                                      fg: p.textPrimary,
                                    ),
                                    if (t.deadlineState == 'overdue')
                                      StatusPill(
                                        label: 'OVERDUE',
                                        bg: p.strongFill,
                                        fg: p.onStrongFill,
                                        icon: Icons.warning_amber_rounded,
                                      )
                                    else if (t.deadlineState == 'due_today')
                                      StatusPill(
                                        label: 'DUE TODAY',
                                        bg: p.surfaceMuted,
                                        fg: p.textPrimary,
                                        borderColor: p.textPrimary,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  t.title,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: p.textPrimary,
                                  ),
                                ),
                                if (t.description.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    t.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: p.textMuted, fontSize: 13),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Due: ${t.dueDate} ${t.dueTime}  •  Assignee: ${t.assigneeName ?? "Unassigned"}  •  Docs: ${t.attachmentCount}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: p.textMuted,
                                      ),
                                    ),
                                    if (state.showingTrash && user.isSuperAdmin)
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          OutlinedButton.icon(
                                            icon: const Icon(Icons.restore, size: 17),
                                            label: const Text('Restore'),
                                            onPressed: () => state.restoreTask(t.id),
                                          ),
                                          OutlinedButton.icon(
                                            icon: Icon(Icons.delete_forever, size: 17, color: p.textPrimary),
                                            label: Text('Purge', style: TextStyle(color: p.textPrimary)),
                                            onPressed: () => _confirmDelete(t, permanent: true),
                                          ),
                                        ],
                                      )
                                    else
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (user.effectiveCanAssignTask)
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                              ),
                                              icon: const Icon(Icons.person_search_outlined, size: 17),
                                              label: Text(t.assignedTo == null ? 'Assign' : 'Reassign'),
                                              onPressed: () => _quickAssign(t),
                                            ),
                                          if (!t.isCompleted && (t.assignedTo == user.id || !user.isWorker))
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 8,
                                                ),
                                              ),
                                              icon: const Icon(Icons.check_circle_outline, size: 17),
                                              label: const Text('Mark Complete'),
                                              onPressed: () => state.updateTaskStatus(
                                                t.id,
                                                status: 'completed',
                                              ),
                                            ),
                                          if (!user.isWorker)
                                            IconButton(
                                              icon: Icon(Icons.delete_outline, color: p.textMuted),
                                              tooltip: 'Delete Task',
                                              onPressed: () => _confirmDelete(t),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
