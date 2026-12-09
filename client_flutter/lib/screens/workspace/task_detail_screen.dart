import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/assignee_hybrid_dropdown.dart';
import '../../widgets/brand_widgets.dart';
import '../../widgets/task_form_dialog.dart';

class TaskDetailScreen extends StatefulWidget {
  final int taskId;

  const TaskDetailScreen({super.key, required this.taskId});

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _commentCtrl = TextEditingController();
  TaskDetailBundle? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bundle = await context.read<AppState>().fetchTaskDetail(widget.taskId);
      if (mounted) setState(() => _detail = bundle);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _downloadAndOpen(TaskAttachment att) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      messenger.showSnackBar(SnackBar(content: Text('Downloading ${att.originalName}...')));
      final saved = await context.read<AppState>().api.downloadAttachment(
        att.taskId,
        att.id,
        att.originalName,
      );
      messenger.showSnackBar(SnackBar(content: Text('Opened $saved')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed to open file: $e')));
    }
  }

  Future<void> _showCompleteDialog(TaskItem task) async {
    final noteCtrl = TextEditingController();
    final proofs = <PlatformFile>[];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Mark Task as Complete'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Completing: "${task.title}"'),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Completion Note / Remarks (Optional)',
                    hintText: 'e.g. Dispatched challan #104, invoice sent...',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    proofs.isEmpty
                        ? 'Attach Completion Proof (Optional)'
                        : '${proofs.length} proof file(s) selected',
                  ),
                  onPressed: () async {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'doc', 'docx', 'xlsx'],
                    );
                    if (picked.isNotEmpty) {
                      setModalState(() => proofs.addAll(picked));
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
              icon: const Icon(Icons.check_circle),
              label: const Text('Confirm Complete'),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      await context.read<AppState>().updateTaskStatus(
        task.id,
        status: 'completed',
        completionNote: noteCtrl.text.trim(),
        proofs: proofs,
      );
      await _load();
    }
  }

  Future<void> _showAssignDialog(TaskItem task) async {
    final state = context.read<AppState>();
    final result = await showAssignTaskDialog(
      context: context,
      assignees: state.assignees,
      initialAssigneeId: task.assignedTo,
      taskTitle: task.title,
    );
    if (result.confirmed && mounted) {
      await state.assignTask(task.id, result.assigneeId);
      await _load();
    }
  }

  Future<void> _deleteTask(TaskItem task) async {
    final p = context.palette;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Task?'),
        content: Text(
          'Move "${task.title}" to Trash? Super Admin can still inspect or restore deleted tasks.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.strongFill,
              foregroundColor: p.onStrongFill,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Task'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await context.read<AppState>().deleteTask(task.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    await context.read<AppState>().addComment(widget.taskId, text);
    _commentCtrl.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.currentUser!;

    return Scaffold(
      appBar: AppBar(title: Text('Task #${widget.taskId}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(child: NoticeBanner(message: _error!, isError: true)),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ResponsiveCenter(
                    maxWidth: 1080,
                    child: ListView(
                      padding: context.pagePadding,
                      children: [
                        _buildTaskCard(user),
                        const SizedBox(height: 16),
                        _buildAttachmentsCard(),
                        const SizedBox(height: 16),
                        _buildCommentsCard(),
                        const SizedBox(height: 16),
                        _buildActivityCard(),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildTaskCard(AppUser user) {
    final p = context.palette;
    final t = _detail!.task;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PriorityBadge(priority: t.priority),
                TaskStatusBadge(status: t.status),
                StatusPill(
                  label: t.categoryName,
                  bg: p.surfaceMuted,
                  fg: p.textPrimary,
                  icon: Icons.category_outlined,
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
                if (t.isDeleted)
                  StatusPill(
                    label: 'IN TRASH',
                    bg: p.strongFill,
                    fg: p.onStrongFill,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              t.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: p.textPrimary,
              ),
            ),
            if (t.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(t.description, style: const TextStyle(fontSize: 14.5, height: 1.5)),
            ],
            const Divider(height: 24),
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                _MetaItem('Due Date & Time', '${t.dueDate} at ${t.dueTime}'),
                _MetaItem('Assigned To', t.assigneeName ?? 'Unassigned'),
                _MetaItem('Created By', t.creatorName ?? '-'),
                if (t.completedAt != null)
                  _MetaItem('Completed By', '${t.completerName ?? "-"} (${t.completedAt!.substring(0, 10)})'),
              ],
            ),
            if (t.completionNote != null && t.completionNote!.isNotEmpty) ...[
              const SizedBox(height: 14),
              NoticeBanner(message: 'Completion Note: ${t.completionNote}'),
            ],
            if (!t.isDeleted) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (t.status == 'pending' && (t.assignedTo == user.id || !user.isWorker))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start Progress'),
                      onPressed: () async {
                        await context.read<AppState>().updateTaskStatus(t.id, status: 'in_progress');
                        await _load();
                      },
                    ),
                  if (!t.isCompleted && (t.assignedTo == user.id || !user.isWorker))
                    ElevatedButton.icon(
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Mark Complete'),
                      onPressed: () => _showCompleteDialog(t),
                    ),
                  if (t.isCompleted && !user.isWorker)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.replay),
                      label: const Text('Reopen Task'),
                      onPressed: () async {
                        await context.read<AppState>().updateTaskStatus(t.id, status: 'pending');
                        await _load();
                      },
                    ),
                  if (user.effectiveCanAssignTask)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_search_outlined),
                      label: const Text('Assign / Reassign'),
                      onPressed: () => _showAssignDialog(t),
                    ),
                  if (!user.isWorker) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                      onPressed: () async {
                        final saved = await showDialog<bool>(
                          context: context,
                          builder: (_) => TaskFormDialog(existingTask: t),
                        );
                        if (saved == true) await _load();
                      },
                    ),
                    OutlinedButton.icon(
                      icon: Icon(Icons.delete_outline, color: p.textPrimary),
                      label: Text('Delete', style: TextStyle(color: p.textPrimary)),
                      onPressed: () => _deleteTask(t),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentsCard() {
    final p = context.palette;
    final attachments = _detail!.attachments;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Documents & Attachments (${attachments.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 10),
            if (attachments.isEmpty)
              Text('No documents attached.', style: TextStyle(color: p.textMuted))
            else
              ...attachments.map((att) {
                final kb = (att.sizeBytes / 1024).ceil();
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.description_outlined, color: p.textPrimary),
                  title: Text(att.originalName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${att.attachmentType == "completion_proof" ? "Completion Proof" : "Task Document"} • $kb KB • Uploaded by ${att.uploaderName ?? "-"}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: Icon(Icons.download_rounded, color: p.primaryContrast),
                    tooltip: 'Download & Open',
                    onPressed: () => _downloadAndOpen(att),
                  ),
                  onTap: () => _downloadAndOpen(att),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentsCard() {
    final p = context.palette;
    final comments = _detail!.comments;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Comments & Updates (${comments.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 10),
            if (!_detail!.task.isDeleted) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Write an update or question...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(onPressed: _postComment, child: const Text('Send')),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (comments.isEmpty)
              Text('No comments yet.', style: TextStyle(color: p.textMuted))
            else
              ...comments.map(
                (c) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${c.authorName} (${c.authorRole.toUpperCase()})',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                            Text(
                              c.createdAt.substring(0, 16).replaceAll('T', ' '),
                              style: TextStyle(color: p.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(c.body),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityCard() {
    final p = context.palette;
    final logs = _detail!.activity;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Task Activity Timeline',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 10),
            ...logs.map(
              (l) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history, size: 18, color: p.textMuted),
                title: Text('${l.action} by ${l.actorName ?? "System"}'),
                subtitle: Text(l.createdAt.substring(0, 19).replaceAll('T', ' ')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final String label;
  final String value;
  const _MetaItem(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: p.textMuted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
      ],
    );
  }
}
