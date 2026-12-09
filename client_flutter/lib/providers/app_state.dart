import 'dart:async';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../services/notification_alert_service.dart';

class OtpSessionState {
  final int userId;
  final String email;
  final bool emailVerified;
  final String? sandboxEmailOtp;

  const OtpSessionState({
    required this.userId,
    required this.email,
    required this.emailVerified,
    this.sandboxEmailOtp,
  });
}

/// Manages session persistence, authentication flows, live user permissions, and Super Admin controls.
class AppState extends ChangeNotifier {
  static const _tokenKey = 'vinay_jwt_token';
  static const _baseUrlKey = 'vinay_api_base_url';
  static const _themeModeKey = 'vinay_theme_mode';

  final ApiClient api = ApiClient();
  final NotificationAlertService notificationAlerts;

  Timer? _notificationPollTimer;
  int? _lastAlertedNotifId;
  bool _pollingInFlight = false;

  AppState({NotificationAlertService? alertService})
      : notificationAlerts = alertService ?? NotificationAlertService();

  bool initializing = true;
  bool busy = false;
  ThemeMode themeMode = ThemeMode.system;
  AppUser? currentUser;

  // Task workspace state
  List<TaskItem> tasks = [];
  List<TaskItem> trashTasks = [];
  List<CategoryItem> categories = [];
  List<AssigneeOption> assignees = [];
  List<AppNotification> notifications = [];
  int unreadNotifications = 0;
  DashboardStats stats = DashboardStats.empty();

  // Super Admin workspace state
  List<AppUser> allUsers = [];
  List<AuditLogItem> auditLogs = [];

  // Active task filters
  String searchQuery = '';
  String? filterPriority;
  String? filterStatus;
  String? filterCategory;
  int? filterAssigneeId;
  bool filterOverdueOnly = false;
  bool filterDueTodayOnly = false;
  bool filterUnassignedOnly = false;
  bool showingTrash = false;

  Future<void> bootstrap() async {
    initializing = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_themeModeKey);
      if (savedTheme == 'light') {
        themeMode = ThemeMode.light;
      } else if (savedTheme == 'dark') {
        themeMode = ThemeMode.dark;
      } else {
        themeMode = ThemeMode.system;
      }
      final savedUrl = prefs.getString(_baseUrlKey);
      if (savedUrl != null && savedUrl.isNotEmpty) {
        api.setBaseUrl(savedUrl);
      }
      final savedToken = prefs.getString(_tokenKey);
      if (savedToken != null && savedToken.isNotEmpty) {
        api.setToken(savedToken);
        await refreshSessionAndData();
        startNotificationPolling();
      }
    } catch (_) {
      await _clearToken();
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_themeModeKey, value);
  }

  Future<void> toggleLightDark(Brightness currentEffectiveBrightness) async {
    final next = currentEffectiveBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(next);
  }

  Future<void> updateServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    api.setBaseUrl(url);
    await prefs.setString(_baseUrlKey, api.baseUrl);
    notifyListeners();
  }

  Future<void> _saveToken(String token) async {
    api.setToken(token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> _clearToken() async {
    stopNotificationPolling();
    _lastAlertedNotifId = null;
    api.setToken(null);
    currentUser = null;
    tasks = [];
    trashTasks = [];
    allUsers = [];
    auditLogs = [];
    notifications = [];
    unreadNotifications = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  void startNotificationPolling() {
    if (currentUser == null || currentUser!.mustChangePassword) return;
    unawaited(notificationAlerts.init());
    _notificationPollTimer?.cancel();
    _notificationPollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => unawaited(pollNotificationsNow()),
    );
  }

  void stopNotificationPolling() {
    _notificationPollTimer?.cancel();
    _notificationPollTimer = null;
  }

  Future<void> pollNotificationsNow() async {
    if (_pollingInFlight || currentUser == null || currentUser!.mustChangePassword) return;
    _pollingInFlight = true;
    try {
      await fetchNotifications();
    } catch (_) {
      // Ignore transient network errors during background polling.
    } finally {
      _pollingInFlight = false;
    }
  }

  @override
  void dispose() {
    stopNotificationPolling();
    super.dispose();
  }

  Future<void> logout() async {
    await _clearToken();
    notifyListeners();
  }

  Future<void> refreshSessionAndData() async {
    final me = await api.getJson('/api/auth/me');
    currentUser = AppUser.fromJson(me['user'] as Map<String, dynamic>);
    if (!currentUser!.mustChangePassword) {
      await refreshWorkspace();
    }
    notifyListeners();
  }

  Future<void> refreshWorkspace() async {
    if (currentUser == null || currentUser!.mustChangePassword) return;
    final futures = <Future<void>>[
      fetchTasks(),
      fetchStats(),
      fetchCategories(),
      fetchNotifications(),
    ];
    if (currentUser!.effectiveCanAssignTask) {
      futures.add(fetchAssignees());
    } else {
      assignees = [];
    }
    if (currentUser!.isSuperAdmin) {
      futures.addAll([fetchTrashTasks(), fetchAllUsers(), fetchAuditLogs()]);
    }
    await Future.wait(futures);
    notifyListeners();
  }

  Future<void> login(String identifier, String password) async {
    final data = await api.postJson('/api/auth/login', data: {
      'identifier': identifier,
      'password': password,
    });
    await _saveToken(data['token'] as String);
    currentUser = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    if (!currentUser!.mustChangePassword) {
      await refreshWorkspace();
      startNotificationPolling();
    }
    notifyListeners();
  }

  Future<OtpSessionState> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String department,
  }) async {
    final data = await api.postJson('/api/auth/register', data: {
      'name': name,
      'email': email,
      'phone': phone,
      'password': password,
      'department': department,
    });
    final sandbox = data['sandboxOtps'] as Map<String, dynamic>?;
    return OtpSessionState(
      userId: (data['userId'] as num).toInt(),
      email: data['email'] as String,
      emailVerified: data['emailVerified'] == true,
      sandboxEmailOtp: (data['sandboxOtp'] as String?) ?? (sandbox?['email'] as String?),
    );
  }

  Future<OtpSessionState> verifySignupOtp({
    required int userId,
    required String currentEmail,
    required String emailCode,
  }) async {
    final data = await api.postJson('/api/auth/verify-otp', data: {
      'userId': userId,
      'emailCode': emailCode,
    });

    if (data['verified'] == true && data['token'] != null) {
      await _saveToken(data['token'] as String);
      currentUser = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      await refreshWorkspace();
      startNotificationPolling();
      notifyListeners();
    }

    return OtpSessionState(
      userId: userId,
      email: currentEmail,
      emailVerified: data['emailVerified'] == true,
    );
  }

  Future<String?> resendSignupOtp(int userId) async {
    final data = await api.postJson('/api/auth/resend-otp', data: {
      'userId': userId,
    });
    return data['sandboxOtp'] as String?;
  }

  Future<void> signInWithGoogle() async {
    final health = await api.getJson('/api/health');
    if (health['googleConfigured'] != true) {
      throw ApiException(
        'Google Sign-In needs GOOGLE_CLIENT_ID configured in server/.env (and Android OAuth setup). Use Email/Phone + Password or Create ID locally.',
      );
    }

    final gsi = GoogleSignIn.instance;
    if (!gsi.supportsAuthenticate()) {
      throw ApiException(
        'Native Google Sign-In is available on Android/Web. On Linux Desktop, please use Email/Phone + Password or Create ID.',
      );
    }

    await gsi.initialize();
    final account = await gsi.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw ApiException('Google did not return an ID token.');
    }

    final data = await api.postJson('/api/auth/google', data: {'idToken': idToken});
    await _saveToken(data['token'] as String);
    currentUser = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    await refreshWorkspace();
    startNotificationPolling();
    notifyListeners();
  }

  Future<Map<String, dynamic>> requestForgotPasswordOtp(String identifier) async {
    return api.postJson('/api/auth/forgot-password/request', data: {
      'identifier': identifier,
    });
  }

  Future<void> resetForgotPassword({
    required int userId,
    required String channel,
    required String code,
    required String newPassword,
  }) async {
    await api.postJson('/api/auth/forgot-password/reset', data: {
      'userId': userId,
      'channel': channel,
      'code': code,
      'newPassword': newPassword,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await api.postJson('/api/auth/change-password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    currentUser = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    await refreshWorkspace();
    notifyListeners();
  }

  Future<void> fetchTasks() async {
    final query = <String, dynamic>{};
    if (searchQuery.trim().isNotEmpty) query['search'] = searchQuery.trim();
    if (filterPriority != null) query['priority'] = filterPriority;
    if (filterStatus != null) query['status'] = filterStatus;
    if (filterCategory != null) query['category'] = filterCategory;
    if (filterAssigneeId != null) query['assignedTo'] = filterAssigneeId;
    if (filterOverdueOnly) query['overdueOnly'] = 'true';
    if (filterDueTodayOnly) query['dueTodayOnly'] = 'true';
    if (filterUnassignedOnly) query['unassignedOnly'] = 'true';

    final data = await api.getJson('/api/tasks', query: query);
    tasks = (data['tasks'] as List? ?? [])
        .map((e) => TaskItem.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<void> fetchTrashTasks() async {
    final data = await api.getJson('/api/tasks', query: {'onlyDeleted': 'true'});
    trashTasks = (data['tasks'] as List? ?? [])
        .map((e) => TaskItem.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<void> fetchStats() async {
    final data = await api.getJson('/api/tasks/stats');
    stats = DashboardStats.fromJson(data);
    notifyListeners();
  }

  Future<void> fetchCategories() async {
    final data = await api.getJson('/api/categories');
    categories = (data['categories'] as List? ?? [])
        .map((e) => CategoryItem.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<void> fetchAssignees() async {
    final data = await api.getJson('/api/users/assignees');
    assignees = (data['assignees'] as List? ?? [])
        .map((e) => AssigneeOption.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<void> fetchNotifications() async {
    final data = await api.getJson('/api/notifications');
    unreadNotifications = (data['unreadCount'] as num?)?.toInt() ?? 0;
    notifications = (data['notifications'] as List? ?? [])
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    await alertForNewNotifications(notifications);
    notifyListeners();
  }

  /// Rings/alerts once for each newly received unread notification without repeating old IDs.
  Future<void> alertForNewNotifications(List<AppNotification> items) async {
    final user = currentUser;
    if (user == null || items.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final key = 'tve_last_notif_id_${user.id}';
    _lastAlertedNotifId ??= prefs.getInt(key) ?? 0;

    final freshUnread = items
        .where((n) => !n.isRead && n.id > _lastAlertedNotifId!)
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    if (freshUnread.isEmpty) return;

    final maxId = freshUnread.last.id;
    _lastAlertedNotifId = maxId;
    await prefs.setInt(key, maxId);

    // Cap burst to the 3 most recent notifications so initial login isn't noisy.
    final toRing = freshUnread.length > 3
        ? freshUnread.sublist(freshUnread.length - 3)
        : freshUnread;
    for (final n in toRing) {
      await notificationAlerts.show(
        id: n.id,
        title: n.title,
        body: n.message,
        taskId: n.taskId,
      );
    }
  }

  Future<void> markNotificationRead(int notificationId) async {
    await api.patchJson('/api/notifications/$notificationId/read');
    await fetchNotifications();
  }

  Future<void> markAllNotificationsRead() async {
    await api.postJson('/api/notifications/read-all');
    await fetchNotifications();
  }

  Future<void> _appendFiles(
    FormData form,
    String fieldName,
    List<PlatformFile> files,
  ) async {
    for (final file in files) {
      final path = file.path;
      final multipart = path != null
          ? await MultipartFile.fromFile(path, filename: file.name)
          : MultipartFile.fromBytes(await file.readAsBytes(), filename: file.name);
      form.files.add(MapEntry(fieldName, multipart));
    }
  }

  Future<void> createTask({
    required String title,
    required String description,
    required String priority,
    required String categoryName,
    required String dueDate,
    required String dueTime,
    int? assignedTo,
    List<PlatformFile> attachments = const [],
  }) async {
    final fields = <String, dynamic>{
      'title': title,
      'description': description,
      'priority': priority,
      'categoryName': categoryName,
      'dueDate': dueDate,
      'dueTime': dueTime,
    };
    if (assignedTo != null) {
      fields['assignedTo'] = assignedTo.toString();
    }
    final form = FormData.fromMap(fields);
    await _appendFiles(form, 'attachments', attachments);

    await api.postMultipart('/api/tasks', form);
    await refreshWorkspace();
  }

  Future<void> updateTask({
    required int taskId,
    required String title,
    required String description,
    required String priority,
    required String categoryName,
    required String dueDate,
    required String dueTime,
    List<int> removedAttachmentIds = const [],
    List<PlatformFile> newAttachments = const [],
  }) async {
    await api.patchJson('/api/tasks/$taskId', data: {
      'title': title,
      'description': description,
      'priority': priority,
      'categoryName': categoryName,
      'dueDate': dueDate,
      'dueTime': dueTime,
    });

    for (final attId in removedAttachmentIds) {
      await api.deleteJson('/api/tasks/$taskId/attachments/$attId');
    }

    if (newAttachments.isNotEmpty) {
      final form = FormData();
      await _appendFiles(form, 'attachments', newAttachments);
      if (form.files.isNotEmpty) {
        await api.postMultipart('/api/tasks/$taskId/attachments', form);
      }
    }
    await refreshWorkspace();
  }

  Future<void> assignTask(int taskId, int? assignedTo) async {
    await api.patchJson('/api/tasks/$taskId/assign', data: {'assignedTo': assignedTo});
    await refreshWorkspace();
  }

  Future<void> updateTaskStatus(
    int taskId, {
    required String status,
    String? completionNote,
    List<PlatformFile> proofs = const [],
  }) async {
    final payload = <String, dynamic>{'status': status};
    if (completionNote != null) {
      payload['completionNote'] = completionNote;
    }

    if (proofs.isEmpty) {
      await api.patchJson('/api/tasks/$taskId/status', data: payload);
    } else {
      final form = FormData.fromMap(payload);
      await _appendFiles(form, 'proofs', proofs);
      await api.patchMultipart('/api/tasks/$taskId/status', form);
    }
    await refreshWorkspace();
  }

  Future<void> deleteTask(int taskId, {bool permanent = false}) async {
    await api.deleteJson(
      '/api/tasks/$taskId',
      query: permanent ? {'permanent': 'true'} : null,
    );
    await refreshWorkspace();
  }

  Future<void> restoreTask(int taskId) async {
    await api.postJson('/api/tasks/$taskId/restore');
    await refreshWorkspace();
  }

  Future<TaskDetailBundle> fetchTaskDetail(int taskId) async {
    final data = await api.getJson('/api/tasks/$taskId');
    return TaskDetailBundle(
      task: TaskItem.fromJson(data['task'] as Map<String, dynamic>),
      attachments: (data['attachments'] as List? ?? [])
          .map((e) => TaskAttachment.fromJson(e as Map<String, dynamic>))
          .toList(),
      comments: (data['comments'] as List? ?? [])
          .map((e) => TaskComment.fromJson(e as Map<String, dynamic>))
          .toList(),
      activity: (data['activity'] as List? ?? [])
          .map((e) => AuditLogItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> addComment(int taskId, String body) async {
    await api.postJson('/api/tasks/$taskId/comments', data: {'body': body});
  }

  Future<void> fetchAllUsers() async {
    final data = await api.getJson('/api/users');
    allUsers = (data['users'] as List? ?? [])
        .map((e) => AppUser.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<Map<String, dynamic>> fetchUserOverview(int userId) async {
    return api.getJson('/api/users/$userId/overview');
  }

  Future<void> updateUserRolePermissions({
    required int userId,
    required String role,
    required bool canAddTask,
    required bool canAssignTask,
    required bool isActive,
  }) async {
    await api.patchJson('/api/users/$userId/role-permissions', data: {
      'role': role,
      'canAddTask': canAddTask,
      'canAssignTask': canAssignTask,
      'isActive': isActive,
    });
    await refreshWorkspace();
  }

  Future<void> fetchAuditLogs() async {
    final data = await api.getJson('/api/audit-logs');
    auditLogs = (data['logs'] as List? ?? [])
        .map((e) => AuditLogItem.fromJson(e as Map<String, dynamic>))
        .toList();
    notifyListeners();
  }

  Future<void> deleteCategory(int categoryId) async {
    await api.deleteJson('/api/categories/$categoryId');
    await fetchCategories();
  }

  void setShowingTrash(bool value) {
    showingTrash = value;
    notifyListeners();
  }

  Future<void> applyDashboardFilter({
    String? status,
    bool overdueOnly = false,
    bool dueTodayOnly = false,
    bool unassignedOnly = false,
    bool trash = false,
  }) async {
    searchQuery = '';
    filterPriority = null;
    filterStatus = status;
    filterCategory = null;
    filterAssigneeId = null;
    filterOverdueOnly = overdueOnly;
    filterDueTodayOnly = dueTodayOnly;
    filterUnassignedOnly = unassignedOnly;
    showingTrash = trash;
    notifyListeners();
    try {
      if (trash) {
        await fetchTrashTasks();
      } else {
        await fetchTasks();
      }
    } catch (_) {
      // Ignore network errors when navigating from offline/test dashboard states.
    }
  }

  void clearFilters() {
    searchQuery = '';
    filterPriority = null;
    filterStatus = null;
    filterCategory = null;
    filterAssigneeId = null;
    filterOverdueOnly = false;
    filterDueTodayOnly = false;
    filterUnassignedOnly = false;
    showingTrash = false;
    notifyListeners();
  }
}
