import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/brand_widgets.dart';

/// Super Admin control center showing all users' data, roles, and Add/Assign Admin permission toggles.
class SuperAdminUsersScreen extends StatefulWidget {
  const SuperAdminUsersScreen({super.key});

  @override
  State<SuperAdminUsersScreen> createState() => _SuperAdminUsersScreenState();
}

class _SuperAdminUsersScreenState extends State<SuperAdminUsersScreen> {
  String _query = '';
  String _roleFilter = 'all';

  Future<void> _openUserDataInspector(AppUser user) async {
    showDialog<void>(
      context: context,
      builder: (_) => _UserDataInspectorDialog(user: user),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();
    final filtered = state.allUsers.where((u) {
      if (_roleFilter != 'all' && u.role != _roleFilter) return false;
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        return u.name.toLowerCase().contains(q) ||
            u.email.toLowerCase().contains(q) ||
            (u.phone?.toLowerCase().contains(q) ?? false) ||
            u.department.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            context.isCompact ? 14 : 20,
            14,
            context.isCompact ? 14 : 20,
            14,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: constraints.maxWidth < 600 ? constraints.maxWidth : 300,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search users by name, email, phone...',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('All')),
                      ButtonSegment(value: 'admin', label: Text('Admins')),
                      ButtonSegment(value: 'user', label: Text('Users')),
                    ],
                    selected: {_roleFilter},
                    onSelectionChanged: (s) => setState(() => _roleFilter = s.first),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.fetchAllUsers,
            child: ListView.separated(
              padding: context.pagePadding,
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final u = filtered[index];
                final s = u.stats;

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, cardConstraints) => Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: cardConstraints.maxWidth),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: p.primary,
                                      foregroundColor: Colors.white,
                                      child: Text(
                                        u.name.isNotEmpty ? u.name[0].toUpperCase() : 'U',
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                u.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 16,
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                              RoleBadge(role: u.role),
                                              if (!u.isActive)
                                                StatusPill(
                                                  label: 'DEACTIVATED',
                                                  bg: p.strongFill,
                                                  fg: p.onStrongFill,
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${u.email} • ${u.phone ?? "No phone"} • ${u.department}',
                                            softWrap: true,
                                            style: TextStyle(color: p.textMuted, fontSize: 12.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openUserDataInspector(u),
                                icon: const Icon(Icons.visibility_outlined, size: 17),
                                label: const Text('Inspect User Data'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            StatusPill(
                              label: u.emailVerified ? 'Email Verified' : 'Email Unverified',
                              bg: u.emailVerified ? p.primaryWash : p.surfaceMuted,
                              fg: u.emailVerified ? p.primaryTextOnWash : p.textMuted,
                            ),
                            StatusPill(
                              label: 'Auth: ${u.authProvider.toUpperCase()}',
                              bg: p.surfaceMuted,
                              fg: p.textPrimary,
                            ),
                            if (s != null)
                              StatusPill(
                                label:
                                    'Assigned: ${s.assignedTotal} (${s.completedCount} done, ${s.overdueCount} overdue) • Created: ${s.createdCount}',
                                bg: p.primaryWash,
                                fg: p.primaryTextOnWash,
                              ),
                          ],
                        ),
                        if (!u.isSuperAdmin) ...[
                          const Divider(height: 22),
                          Wrap(
                            spacing: 20,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Admin Role',
                                      style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(width: 6),
                                  Switch(
                                    value: u.isAdmin,
                                    onChanged: (makeAdmin) => state.updateUserRolePermissions(
                                      userId: u.id,
                                      role: makeAdmin ? 'admin' : 'user',
                                      canAddTask: makeAdmin ? u.canAddTask : false,
                                      canAssignTask: makeAdmin ? u.canAssignTask : false,
                                      isActive: u.isActive,
                                    ),
                                  ),
                                ],
                              ),
                              if (u.isAdmin) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text('1. Add Task',
                                        style: TextStyle(fontWeight: FontWeight.w700)),
                                    const SizedBox(width: 6),
                                    Switch(
                                      value: u.canAddTask,
                                      onChanged: (v) => state.updateUserRolePermissions(
                                        userId: u.id,
                                        role: 'admin',
                                        canAddTask: v,
                                        canAssignTask: u.canAssignTask,
                                        isActive: u.isActive,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text('2. Assign Task',
                                        style: TextStyle(fontWeight: FontWeight.w700)),
                                    const SizedBox(width: 6),
                                    Switch(
                                      value: u.canAssignTask,
                                      onChanged: (v) => state.updateUserRolePermissions(
                                        userId: u.id,
                                        role: 'admin',
                                        canAddTask: u.canAddTask,
                                        canAssignTask: v,
                                        isActive: u.isActive,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Active',
                                      style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(width: 6),
                                  Switch(
                                    value: u.isActive,
                                    onChanged: (v) => state.updateUserRolePermissions(
                                      userId: u.id,
                                      role: u.role,
                                      canAddTask: u.canAddTask,
                                      canAssignTask: u.canAssignTask,
                                      isActive: v,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ],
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

class _UserDataInspectorDialog extends StatefulWidget {
  final AppUser user;
  const _UserDataInspectorDialog({required this.user});

  @override
  State<_UserDataInspectorDialog> createState() => _UserDataInspectorDialogState();
}

class _UserDataInspectorDialogState extends State<_UserDataInspectorDialog> {
  Map<String, dynamic>? _overview;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await context.read<AppState>().fetchUserOverview(widget.user.id);
    if (mounted) {
      setState(() {
        _overview = data;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final assigned = (_overview?['assignedTasks'] as List?) ?? [];
    final created = (_overview?['createdTasks'] as List?) ?? [];
    final activity = (_overview?['recentActivity'] as List?) ?? [];

    return Dialog(
      backgroundColor: p.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.headerBg,
                border: Border(bottom: BorderSide(color: p.border)),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'User Data: ${widget.user.name}',
                      style: TextStyle(color: p.onHeader, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: p.onHeaderMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        Text(
                          'Assigned Tasks (${assigned.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 6),
                        if (assigned.isEmpty)
                          Text('No assigned tasks.', style: TextStyle(color: p.textMuted))
                        else
                          ...assigned.map((t) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(t['title']?.toString() ?? ''),
                                subtitle: Text(
                                  '${t['category_name']} • ${t['status']} • Due ${t['due_date']} ${t['due_time']}',
                                ),
                              )),
                        const Divider(height: 24),
                        Text(
                          'Created Tasks (${created.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 6),
                        if (created.isEmpty)
                          Text('No created tasks.', style: TextStyle(color: p.textMuted))
                        else
                          ...created.map((t) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(t['title']?.toString() ?? ''),
                                subtitle: Text(
                                  'Assigned to: ${t['assignee_name'] ?? "Unassigned"} • ${t['status']}',
                                ),
                              )),
                        const Divider(height: 24),
                        Text(
                          'Recent Audit Activity (${activity.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 6),
                        ...activity.map((a) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${a['action']} (${a['entity_type']})'),
                              subtitle: Text(a['created_at']?.toString() ?? ''),
                            )),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
