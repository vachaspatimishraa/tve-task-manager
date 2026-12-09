import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/responsive.dart';
import 'assignee_hybrid_dropdown.dart';
import 'brand_widgets.dart';
import 'category_hybrid_dropdown.dart';

/// Task Creation & Edit dialog containing all Vinay Enterprises task fields and attachments.
class TaskFormDialog extends StatefulWidget {
  final TaskItem? existingTask;

  const TaskFormDialog({super.key, this.existingTask});

  @override
  State<TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<TaskFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;

  String _priority = 'medium';
  String _categoryName = 'Sales';
  late DateTime _dueDate;
  late TimeOfDay _dueTime;
  int? _assignedTo;
  final List<PlatformFile> _pickedFiles = [];
  List<TaskAttachment> _existingAttachments = [];
  final List<int> _removedAttachmentIds = [];
  bool _loadingAttachments = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTask;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    if (t != null) {
      _priority = t.priority;
      _categoryName = t.categoryName;
      _dueDate = DateTime.tryParse(t.dueDate) ?? DateTime.now().add(const Duration(days: 1));
      final parts = t.dueTime.split(':');
      _dueTime = TimeOfDay(
        hour: int.tryParse(parts.first) ?? 17,
        minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
      );
      _assignedTo = t.assignedTo;
      if (t.attachmentCount > 0) {
        _loadingAttachments = true;
        _loadExistingAttachments(t.id);
      }
    } else {
      _dueDate = DateTime.now();
      _dueTime = const TimeOfDay(hour: 18, minute: 0);
    }
  }

  Future<void> _loadExistingAttachments(int taskId) async {
    try {
      final bundle = await context.read<AppState>().fetchTaskDetail(taskId);
      if (mounted) {
        setState(() {
          _existingAttachments = bundle.attachments;
          _loadingAttachments = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDocuments() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Attach Documents to Task',
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'csv', 'txt', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isNotEmpty) {
      setState(() => _pickedFiles.addAll(files));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final state = context.read<AppState>();
    try {
      if (widget.existingTask == null) {
        await state.createTask(
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          priority: _priority,
          categoryName: _categoryName.trim(),
          dueDate: _formatDate(_dueDate),
          dueTime: _formatTime(_dueTime),
          assignedTo: state.currentUser!.effectiveCanAssignTask ? _assignedTo : null,
          attachments: _pickedFiles,
        );
      } else {
        await state.updateTask(
          taskId: widget.existingTask!.id,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          priority: _priority,
          categoryName: _categoryName.trim(),
          dueDate: _formatDate(_dueDate),
          dueTime: _formatTime(_dueTime),
          removedAttachmentIds: _removedAttachmentIds,
          newAttachments: _pickedFiles,
        );
        if (state.currentUser!.effectiveCanAssignTask &&
            _assignedTo != widget.existingTask!.assignedTo) {
          await state.assignTask(widget.existingTask!.id, _assignedTo);
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();
    final canAssign = state.currentUser?.effectiveCanAssignTask == true;
    final isEdit = widget.existingTask != null;

    final compact = context.isCompact;
    return Dialog(
      backgroundColor: p.canvas,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 20,
        vertical: compact ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: p.headerBg,
                border: Border(bottom: BorderSide(color: p.border)),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Icon(Icons.assignment_add, color: p.primaryContrast),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isEdit ? 'Edit Task' : 'Create New Task',
                      style: TextStyle(
                        color: p.onHeader,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: p.onHeaderMuted),
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        NoticeBanner(message: _error!, isError: true),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Task Title *',
                          hintText: 'e.g. Follow up on Wholesale Sales Invoice #402',
                          prefixIcon: Icon(Icons.title),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().length < 2) ? 'Enter a title (min 2 chars).' : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description / Instructions',
                          hintText: 'Include client details, SOP steps, or deliverables...',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Priority *',
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ['low', 'medium', 'high', 'urgent'].map((level) {
                          final selected = _priority == level;
                          return ChoiceChip(
                            label: Text(level.toUpperCase()),
                            selected: selected,
                            selectedColor: p.primary,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : p.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setState(() => _priority = level),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      CategoryHybridDropdown(
                        categories: state.categories,
                        initialValue: _categoryName,
                        onChanged: (val) => _categoryName = val,
                      ),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final dateBtn = OutlinedButton.icon(
                            icon: const Icon(Icons.calendar_today_outlined, size: 18),
                            label: Text('Due Date: ${_formatDate(_dueDate)}'),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _dueDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) setState(() => _dueDate = picked);
                            },
                          );
                          final timeBtn = OutlinedButton.icon(
                            icon: const Icon(Icons.access_time, size: 18),
                            label: Text('Due Time: ${_formatTime(_dueTime)}'),
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: _dueTime,
                              );
                              if (picked != null) setState(() => _dueTime = picked);
                            },
                          );
                          if (constraints.maxWidth < 400) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                dateBtn,
                                const SizedBox(height: 10),
                                timeBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: dateBtn),
                              const SizedBox(width: 12),
                              Expanded(child: timeBtn),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      if (canAssign)
                        AssigneeHybridDropdown(
                          assignees: state.assignees,
                          selectedAssigneeId: _assignedTo,
                          onChanged: (val) => _assignedTo = val,
                        )
                      else
                        const NoticeBanner(
                          message:
                              'You have "Add Task" without "Assign Task" permission. This task will be saved to the Unassigned Queue.',
                        ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Task Attachments (PDF, Word, Excel, Images)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.attach_file, size: 18),
                            label: const Text('Add Docs'),
                            onPressed: _pickDocuments,
                          ),
                        ],
                      ),
                      if (_loadingAttachments) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                      ] else if (_existingAttachments.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Existing Docs (tap × to remove):',
                          style: TextStyle(fontSize: 12, color: p.textMuted, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _existingAttachments.map((att) {
                            final kb = (att.sizeBytes / 1024).ceil();
                            return Chip(
                              avatar: Icon(Icons.description_outlined, size: 16, color: p.primaryContrast),
                              label: Text('${att.originalName} ($kb KB)'),
                              deleteIcon: const Icon(Icons.delete_outline, size: 17),
                              deleteButtonTooltipMessage: 'Delete document',
                              onDeleted: () => setState(() {
                                _removedAttachmentIds.add(att.id);
                                _existingAttachments.removeWhere((e) => e.id == att.id);
                              }),
                            );
                          }).toList(),
                        ),
                      ],
                      if (_pickedFiles.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _pickedFiles.asMap().entries.map((entry) {
                            final f = entry.value;
                            final bytes = f.lengthSync();
                            final sizeLabel = bytes != null ? ' (${(bytes / 1024).ceil()} KB)' : '';
                            return Chip(
                              avatar: const Icon(Icons.insert_drive_file_outlined, size: 16),
                              label: Text('${f.name}$sizeLabel'),
                              onDeleted: () => setState(() => _pickedFiles.removeAt(entry.key)),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(isEdit ? 'Save Changes' : 'Create Task'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
