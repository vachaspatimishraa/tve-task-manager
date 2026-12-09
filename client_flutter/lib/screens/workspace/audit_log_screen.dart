import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';

class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: state.refreshWorkspace,
      child: ListView(
        padding: context.pagePadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Company Categories',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: state.categories.map((cat) {
                      return Chip(
                        label: Text('${cat.name} (${cat.taskCount})'),
                        onDeleted: cat.isDefault ? null : () => state.deleteCategory(cat.id),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'System Audit Trail',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: p.textPrimary,
                    ),
                  ),
                  const Divider(height: 20),
                  ...state.auditLogs.map(
                    (log) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(Icons.receipt_long, color: p.textPrimary, size: 19),
                      title: Text(
                        '${log.action} • ${log.entityType} #${log.entityId ?? "-"}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Actor: ${log.actorName ?? "System"} (${log.actorEmail ?? "-"}) • ${log.detailsJson}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        log.createdAt.substring(0, 16).replaceAll('T', ' '),
                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
