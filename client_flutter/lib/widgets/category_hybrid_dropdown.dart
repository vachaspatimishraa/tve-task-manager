import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Searchable category selector with inline creation.
class CategoryHybridDropdown extends StatefulWidget {
  final List<CategoryItem> categories;
  final String initialValue;
  final ValueChanged<String> onChanged;

  const CategoryHybridDropdown({
    super.key,
    required this.categories,
    required this.initialValue,
    required this.onChanged,
  });

  @override
  State<CategoryHybridDropdown> createState() => _CategoryHybridDropdownState();
}

class _CategoryHybridDropdownState extends State<CategoryHybridDropdown> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _open = false;
  bool _isFiltering = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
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
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<CategoryItem> _filtered() {
    if (!_isFiltering) return widget.categories;
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) return widget.categories;
    return widget.categories
        .where((c) => c.name.toLowerCase().contains(query))
        .toList();
  }

  bool _exactMatchExists(String value) {
    final lower = value.trim().toLowerCase();
    return widget.categories.any((c) => c.name.toLowerCase() == lower);
  }

  void _selectCategory(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.fromPosition(TextPosition(offset: value.length));
    widget.onChanged(value);
    setState(() {
      _open = false;
      _isFiltering = false;
    });
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final typed = _controller.text.trim();
    final filtered = _filtered();
    final showCreateOption = typed.length >= 2 && !_exactMatchExists(typed);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _controller,
          focusNode: _focusNode,
          decoration: InputDecoration(
            labelText: 'Category (Pick or Type Custom) *',
            hintText: 'e.g. Sales, Operations, or type a new category...',
            prefixIcon: const Icon(Icons.category_outlined),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    tooltip: 'Clear category',
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged('');
                      setState(() => _open = true);
                    },
                  ),
                IconButton(
                  icon: Icon(_open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
                  tooltip: 'Toggle category options',
                  onPressed: () => setState(() {
                    _open = !_open;
                    _isFiltering = false;
                  }),
                ),
              ],
            ),
          ),
          onChanged: (val) {
            widget.onChanged(val.trim());
            setState(() {
              _open = true;
              _isFiltering = true;
            });
          },
          validator: (val) {
            final clean = (val ?? '').trim();
            if (clean.length < 2) {
              return 'Select or type a category (min 2 chars).';
            }
            return null;
          },
        ),
        if (_open)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 210),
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
                  if (showCreateOption)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.add_circle, color: p.primaryContrast),
                      title: Text(
                        'Create & use "$typed"',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      subtitle: const Text('Saves to company category dropdown'),
                      onTap: () => _selectCategory(typed),
                    ),
                  ...filtered.map(
                    (cat) => ListTile(
                      dense: true,
                      leading: Icon(
                        cat.isDefault ? Icons.bookmark_outline : Icons.label_outline,
                        size: 18,
                        color: p.textPrimary,
                      ),
                      title: Text(cat.name, style: TextStyle(fontWeight: FontWeight.w600, color: p.textPrimary)),
                      trailing: cat.name.toLowerCase() == typed.toLowerCase()
                          ? Icon(Icons.check, size: 18, color: p.primaryContrast)
                          : null,
                      onTap: () => _selectCategory(cat.name),
                    ),
                  ),
                  if (filtered.isEmpty && !showCreateOption)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Type at least 2 characters to create a custom category.',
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
