import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Searchable employee selector for task assignment.
class AssigneeHybridDropdown extends StatefulWidget {
  final List<AssigneeOption> assignees;
  final int? selectedAssigneeId;
  final ValueChanged<int?> onChanged;
  final String labelText;
  final bool allowUnassigned;

  const AssigneeHybridDropdown({
    super.key,
    required this.assignees,
    required this.selectedAssigneeId,
    required this.onChanged,
    this.labelText = 'Assign To User (Search Name, Phone, Email or Dept)',
    this.allowUnassigned = true,
  });

  @override
  State<AssigneeHybridDropdown> createState() => _AssigneeHybridDropdownState();
}

class _AssigneeHybridDropdownState extends State<AssigneeHybridDropdown> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _open = false;
  bool _isFiltering = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _labelForId(widget.selectedAssigneeId));
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        setState(() {
          _open = true;
          _isFiltering = false;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant AssigneeHybridDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedAssigneeId != widget.selectedAssigneeId && !_focusNode.hasFocus) {
      _controller.text = _labelForId(widget.selectedAssigneeId);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _labelForId(int? id) {
    if (id == null) return '';
    for (final a in widget.assignees) {
      if (a.id == id) {
        return '${a.name} (${a.department})';
      }
    }
    return '';
  }

  List<AssigneeOption> _filtered() {
    if (!_isFiltering) return widget.assignees;
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) return widget.assignees;
    return widget.assignees.where((a) {
      return a.name.toLowerCase().contains(query) ||
          a.email.toLowerCase().contains(query) ||
          (a.phone?.toLowerCase().contains(query) ?? false) ||
          a.department.toLowerCase().contains(query) ||
          a.role.toLowerCase().contains(query);
    }).toList();
  }

  void _select(AssigneeOption? option) {
    final text = option == null ? '' : '${option.name} (${option.department})';
    _controller.text = text;
    _controller.selection = TextSelection.fromPosition(TextPosition(offset: text.length));
    widget.onChanged(option?.id);
    setState(() {
      _open = false;
      _isFiltering = false;
    });
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filtered = _filtered();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _controller,
          focusNode: _focusNode,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: 'Type name, phone, email, or department...',
            prefixIcon: const Icon(Icons.person_search_outlined),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_controller.text.isNotEmpty || widget.selectedAssigneeId != null)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    tooltip: 'Clear / Unassign',
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged(null);
                      setState(() {
                        _open = true;
                        _isFiltering = false;
                      });
                    },
                  ),
                IconButton(
                  icon: Icon(_open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
                  tooltip: 'Toggle user list',
                  onPressed: () => setState(() {
                    _open = !_open;
                    _isFiltering = false;
                  }),
                ),
              ],
            ),
          ),
          onChanged: (_) {
            setState(() {
              _open = true;
              _isFiltering = true;
            });
          },
        ),
        if (_open)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 230),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.primaryContrast, width: 1.2),
              boxShadow: const [
                BoxShadow(color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, 4)),
              ],
            ),
            child: Material(
              color: p.surface,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  if (widget.allowUnassigned)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.person_off_outlined, size: 18, color: p.textMuted),
                      title: Text(
                        'Leave Unassigned (Assign Later)',
                        style: TextStyle(fontWeight: FontWeight.w600, color: p.textMuted),
                      ),
                      trailing: widget.selectedAssigneeId == null
                          ? Icon(Icons.check, size: 18, color: p.primaryContrast)
                          : null,
                      onTap: () => _select(null),
                    ),
                  ...filtered.map((user) {
                    final selected = widget.selectedAssigneeId == user.id;
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: p.primary,
                        foregroundColor: Colors.white,
                        child: Text(
                          user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                      title: Text(
                        '${user.name} • ${user.department}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: p.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        '${user.role.toUpperCase()} • ${user.phone ?? user.email}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                      ),
                      trailing: selected
                          ? Icon(Icons.check_circle, size: 18, color: p.primaryContrast)
                          : null,
                      onTap: () => _select(user),
                    );
                  }),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'No matching verified users found.',
                        style: TextStyle(color: p.textMuted, fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Shared modal dialog embedding AssigneeHybridDropdown for fast task assignment/reassignment.
Future<({bool confirmed, int? assigneeId})> showAssignTaskDialog({
  required BuildContext context,
  required List<AssigneeOption> assignees,
  required int? initialAssigneeId,
  required String taskTitle,
}) async {
  int? selected = initialAssigneeId;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Assign / Reassign Task'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Task: "$taskTitle"',
                style: TextStyle(color: ctx.palette.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              AssigneeHybridDropdown(
                assignees: assignees,
                selectedAssigneeId: selected,
                onChanged: (val) => selected = val,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton.icon(
          icon: const Icon(Icons.person_add_alt_1, size: 18),
          label: const Text('Save Assignee'),
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return (confirmed: ok == true, assigneeId: selected);
}
