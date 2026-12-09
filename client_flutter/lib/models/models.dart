class UserTaskStats {
  final int assignedTotal;
  final int pendingCount;
  final int inProgressCount;
  final int completedCount;
  final int overdueCount;
  final int createdCount;

  const UserTaskStats({
    required this.assignedTotal,
    required this.pendingCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.overdueCount,
    required this.createdCount,
  });

  factory UserTaskStats.fromJson(Map<String, dynamic> json) {
    return UserTaskStats(
      assignedTotal: (json['assignedTotal'] as num?)?.toInt() ?? 0,
      pendingCount: (json['pendingCount'] as num?)?.toInt() ?? 0,
      inProgressCount: (json['inProgressCount'] as num?)?.toInt() ?? 0,
      completedCount: (json['completedCount'] as num?)?.toInt() ?? 0,
      overdueCount: (json['overdueCount'] as num?)?.toInt() ?? 0,
      createdCount: (json['createdCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppUser {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String authProvider;
  final String role; // 'super_admin' | 'admin' | 'user'
  final String department;
  final bool canAddTask;
  final bool canAssignTask;
  final bool emailVerified;
  final bool phoneVerified;
  final bool isActive;
  final bool mustChangePassword;
  final String createdAt;
  final UserTaskStats? stats;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.authProvider,
    required this.role,
    required this.department,
    required this.canAddTask,
    required this.canAssignTask,
    required this.emailVerified,
    required this.phoneVerified,
    required this.isActive,
    required this.mustChangePassword,
    required this.createdAt,
    this.stats,
  });

  bool get isSuperAdmin => role == 'super_admin';
  bool get isAdmin => role == 'admin';
  bool get isWorker => role == 'user';
  bool get effectiveCanAddTask => isSuperAdmin || (isAdmin && canAddTask);
  bool get effectiveCanAssignTask => isSuperAdmin || (isAdmin && canAssignTask);
  bool get effectiveCanDeleteTask => isSuperAdmin || isAdmin;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phone: json['phone'] as String?,
      authProvider: json['authProvider'] as String? ?? 'local',
      role: json['role'] as String? ?? 'user',
      department: json['department'] as String? ?? 'General',
      canAddTask: json['canAddTask'] == true,
      canAssignTask: json['canAssignTask'] == true,
      emailVerified: json['emailVerified'] == true,
      phoneVerified: json['phoneVerified'] == true,
      isActive: json['isActive'] != false,
      mustChangePassword: json['mustChangePassword'] == true,
      createdAt: json['createdAt'] as String? ?? '',
      stats: json['stats'] is Map<String, dynamic>
          ? UserTaskStats.fromJson(json['stats'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AssigneeOption {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final String department;

  const AssigneeOption({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.department,
  });

  factory AssigneeOption.fromJson(Map<String, dynamic> json) {
    return AssigneeOption(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phone: json['phone'] as String?,
      role: json['role'] as String? ?? 'user',
      department: json['department'] as String? ?? 'General',
    );
  }
}

class CategoryItem {
  final int id;
  final String name;
  final bool isDefault;
  final int taskCount;

  const CategoryItem({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.taskCount,
  });

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      isDefault: json['is_default'] == 1 || json['isDefault'] == true,
      taskCount: (json['task_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class TaskItem {
  final int id;
  final String title;
  final String description;
  final String priority; // 'low' | 'medium' | 'high' | 'urgent'
  final int? categoryId;
  final String categoryName;
  final String dueDate;
  final String dueTime;
  final String dueAt;
  final String deadlineState; // 'completed' | 'overdue' | 'due_today' | 'upcoming'
  final String status; // 'pending' | 'in_progress' | 'completed'
  final int createdBy;
  final String? creatorName;
  final int? assignedTo;
  final String? assigneeName;
  final String? assigneeEmail;
  final String? assignerName;
  final String? completerName;
  final String? completedAt;
  final String? completionNote;
  final String? deletedAt;
  final String? deleterName;
  final int attachmentCount;
  final int commentCount;
  final String createdAt;

  const TaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.priority,
    required this.categoryId,
    required this.categoryName,
    required this.dueDate,
    required this.dueTime,
    required this.dueAt,
    required this.deadlineState,
    required this.status,
    required this.createdBy,
    required this.creatorName,
    required this.assignedTo,
    required this.assigneeName,
    required this.assigneeEmail,
    required this.assignerName,
    required this.completerName,
    required this.completedAt,
    required this.completionNote,
    required this.deletedAt,
    required this.deleterName,
    required this.attachmentCount,
    required this.commentCount,
    required this.createdAt,
  });

  bool get isCompleted => status == 'completed';
  bool get isDeleted => deletedAt != null;

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      priority: json['priority'] as String? ?? 'medium',
      categoryId: (json['categoryId'] as num?)?.toInt(),
      categoryName: json['categoryName'] as String? ?? '',
      dueDate: json['dueDate'] as String? ?? '',
      dueTime: json['dueTime'] as String? ?? '',
      dueAt: json['dueAt'] as String? ?? '',
      deadlineState: json['deadlineState'] as String? ?? 'upcoming',
      status: json['status'] as String? ?? 'pending',
      createdBy: (json['createdBy'] as num?)?.toInt() ?? 0,
      creatorName: json['creatorName'] as String?,
      assignedTo: (json['assignedTo'] as num?)?.toInt(),
      assigneeName: json['assigneeName'] as String?,
      assigneeEmail: json['assigneeEmail'] as String?,
      assignerName: json['assignerName'] as String?,
      completerName: json['completerName'] as String?,
      completedAt: json['completedAt'] as String?,
      completionNote: json['completionNote'] as String?,
      deletedAt: json['deletedAt'] as String?,
      deleterName: json['deleterName'] as String?,
      attachmentCount: (json['attachmentCount'] as num?)?.toInt() ?? 0,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class TaskAttachment {
  final int id;
  final int taskId;
  final String? uploaderName;
  final String attachmentType;
  final String originalName;
  final String mimeType;
  final int sizeBytes;
  final String createdAt;

  const TaskAttachment({
    required this.id,
    required this.taskId,
    required this.uploaderName,
    required this.attachmentType,
    required this.originalName,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory TaskAttachment.fromJson(Map<String, dynamic> json) {
    return TaskAttachment(
      id: (json['id'] as num).toInt(),
      taskId: (json['taskId'] as num).toInt(),
      uploaderName: json['uploaderName'] as String?,
      attachmentType: json['attachmentType'] as String? ?? 'task_doc',
      originalName: json['originalName'] as String? ?? 'document',
      mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class TaskComment {
  final int id;
  final int taskId;
  final int userId;
  final String authorName;
  final String authorRole;
  final String body;
  final String createdAt;

  const TaskComment({
    required this.id,
    required this.taskId,
    required this.userId,
    required this.authorName,
    required this.authorRole,
    required this.body,
    required this.createdAt,
  });

  factory TaskComment.fromJson(Map<String, dynamic> json) {
    return TaskComment(
      id: (json['id'] as num).toInt(),
      taskId: (json['taskId'] as num).toInt(),
      userId: (json['userId'] as num).toInt(),
      authorName: json['authorName'] as String? ?? 'Unknown',
      authorRole: json['authorRole'] as String? ?? 'user',
      body: json['body'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class AuditLogItem {
  final int id;
  final String action;
  final String entityType;
  final int? entityId;
  final String detailsJson;
  final String createdAt;
  final String? actorName;
  final String? actorEmail;
  final String? actorRole;

  const AuditLogItem({
    required this.id,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.detailsJson,
    required this.createdAt,
    required this.actorName,
    required this.actorEmail,
    required this.actorRole,
  });

  factory AuditLogItem.fromJson(Map<String, dynamic> json) {
    return AuditLogItem(
      id: (json['id'] as num).toInt(),
      action: json['action'] as String? ?? '',
      entityType: json['entityType'] as String? ?? '',
      entityId: (json['entityId'] as num?)?.toInt(),
      detailsJson: json['detailsJson'] as String? ?? '{}',
      createdAt: json['createdAt'] as String? ?? '',
      actorName: json['actorName'] as String?,
      actorEmail: json['actorEmail'] as String?,
      actorRole: json['actorRole'] as String?,
    );
  }
}

class TaskDetailBundle {
  final TaskItem task;
  final List<TaskAttachment> attachments;
  final List<TaskComment> comments;
  final List<AuditLogItem> activity;

  const TaskDetailBundle({
    required this.task,
    required this.attachments,
    required this.comments,
    required this.activity,
  });
}

class AppNotification {
  final int id;
  final int? taskId;
  final String title;
  final String message;
  final bool isRead;
  final String createdAt;

  const AppNotification({
    required this.id,
    required this.taskId,
    required this.title,
    required this.message,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: (json['id'] as num).toInt(),
      taskId: (json['taskId'] as num?)?.toInt(),
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      isRead: json['isRead'] == true,
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class DashboardStats {
  final int total;
  final int pending;
  final int inProgress;
  final int completed;
  final int overdue;
  final int dueToday;
  final int unassigned;
  final int trashed;
  final List<Map<String, dynamic>> byCategory;
  final List<Map<String, dynamic>> byAssignee;

  const DashboardStats({
    required this.total,
    required this.pending,
    required this.inProgress,
    required this.completed,
    required this.overdue,
    required this.dueToday,
    required this.unassigned,
    required this.trashed,
    required this.byCategory,
    required this.byAssignee,
  });

  factory DashboardStats.empty() => const DashboardStats(
    total: 0,
    pending: 0,
    inProgress: 0,
    completed: 0,
    overdue: 0,
    dueToday: 0,
    unassigned: 0,
    trashed: 0,
    byCategory: [],
    byAssignee: [],
  );

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>? ?? {};
    return DashboardStats(
      total: (stats['total'] as num?)?.toInt() ?? 0,
      pending: (stats['pending'] as num?)?.toInt() ?? 0,
      inProgress: (stats['inProgress'] as num?)?.toInt() ?? 0,
      completed: (stats['completed'] as num?)?.toInt() ?? 0,
      overdue: (stats['overdue'] as num?)?.toInt() ?? 0,
      dueToday: (stats['dueToday'] as num?)?.toInt() ?? 0,
      unassigned: (stats['unassigned'] as num?)?.toInt() ?? 0,
      trashed: (stats['trashed'] as num?)?.toInt() ?? 0,
      byCategory: List<Map<String, dynamic>>.from(json['byCategory'] as List? ?? []),
      byAssignee: List<Map<String, dynamic>>.from(json['byAssignee'] as List? ?? []),
    );
  }
}
