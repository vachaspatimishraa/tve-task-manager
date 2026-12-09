import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinay_task_manager/main.dart';
import 'package:vinay_task_manager/models/models.dart';
import 'package:vinay_task_manager/providers/app_state.dart';
import 'package:vinay_task_manager/screens/auth/login_screen.dart';
import 'package:vinay_task_manager/screens/workspace/app_shell.dart';
import 'package:vinay_task_manager/screens/workspace/dashboard_screen.dart';
import 'package:vinay_task_manager/services/notification_alert_service.dart';
import 'package:vinay_task_manager/theme/app_theme.dart';
import 'package:vinay_task_manager/widgets/assignee_hybrid_dropdown.dart';
import 'package:vinay_task_manager/widgets/category_hybrid_dropdown.dart';

void main() {
  testWidgets('Login screen displays Email/Password, Google, Forgot Password, and Create ID',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.initializing = false;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          darkTheme: AppTheme.darkTheme(),
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TVE'), findsOneWidget);
    expect(find.text('Task Manager'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Create ID'), findsOneWidget);
    expect(find.byIcon(Icons.brightness_auto_outlined), findsNothing);
    expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
    expect(find.byIcon(Icons.light_mode_outlined), findsNothing);
  });

  testWidgets('App responds to system brightness and lets user switch Light <-> Dark via Avatar menu',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.initializing = false;

    // 1. Default ThemeMode.system follows platform dark mode automatically.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const VinayTaskManagerApp(),
      ),
    );
    await tester.pumpAndSettle();

    BuildContext ctx = tester.element(find.byType(LoginScreen));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(Theme.of(ctx).scaffoldBackgroundColor, AppPalette.dark.canvas);

    // 2. Following system light mode when OS switches back to light.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    ctx = tester.element(find.byType(LoginScreen));
    expect(Theme.of(ctx).brightness, Brightness.light);
    expect(Theme.of(ctx).scaffoldBackgroundColor, AppPalette.light.canvas);

    // 3. Log in a mock user and verify Avatar menu toggles Light -> Dark -> Light.
    state.currentUser = const AppUser(
      id: 1,
      name: 'Vinay Admin',
      email: 'admin@vinay.test',
      phone: '+919999999999',
      authProvider: 'local',
      role: 'super_admin',
      department: 'Executive',
      canAddTask: true,
      canAssignTask: true,
      emailVerified: true,
      phoneVerified: true,
      isActive: true,
      mustChangePassword: false,
      createdAt: '2026-12-08',
    );
    state.notifyListeners();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_circle));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch to Dark Mode'));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.dark);

    await tester.tap(find.byIcon(Icons.account_circle));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch to Light Mode'));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.light);
  });

  testWidgets('CategoryHybridDropdown supports preset categories and inline custom category creation',
      (WidgetTester tester) async {
    String selected = 'Sales';
    const categories = [
      CategoryItem(id: 1, name: 'Sales', isDefault: true, taskCount: 3),
      CategoryItem(id: 2, name: 'Operations', isDefault: true, taskCount: 1),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CategoryHybridDropdown(
              categories: categories,
              initialValue: selected,
              onChanged: (val) => selected = val,
            ),
          ),
        ),
      ),
    );

    final field = find.byType(TextFormField);
    await tester.tap(field);
    await tester.pumpAndSettle();

    expect(find.text('Sales'), findsWidgets);
    expect(find.text('Operations'), findsOneWidget);

    await tester.enterText(field, 'Tender Follow-up');
    await tester.pumpAndSettle();

    expect(find.text('Create & use "Tender Follow-up"'), findsOneWidget);
    await tester.tap(find.text('Create & use "Tender Follow-up"'));
    await tester.pumpAndSettle();

    expect(selected, 'Tender Follow-up');
  });

  testWidgets('AssigneeHybridDropdown filters users fast by name, phone, or department',
      (WidgetTester tester) async {
    int? selectedId;
    const assignees = [
      AssigneeOption(
        id: 10,
        name: 'Amit Sharma',
        email: 'amit@vinay.test',
        phone: '+919876543210',
        role: 'user',
        department: 'Sales',
      ),
      AssigneeOption(
        id: 11,
        name: 'Riya Verma',
        email: 'riya@vinay.test',
        phone: '+919811112222',
        role: 'user',
        department: 'Dispatch',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AssigneeHybridDropdown(
              assignees: assignees,
              selectedAssigneeId: selectedId,
              onChanged: (val) => selectedId = val,
            ),
          ),
        ),
      ),
    );

    final field = find.byType(TextFormField);
    await tester.tap(field);
    await tester.pumpAndSettle();

    expect(find.text('Amit Sharma • Sales'), findsOneWidget);
    expect(find.text('Riya Verma • Dispatch'), findsOneWidget);

    await tester.enterText(field, 'Dispatch');
    await tester.pumpAndSettle();

    expect(find.text('Amit Sharma • Sales'), findsNothing);
    expect(find.text('Riya Verma • Dispatch'), findsOneWidget);

    await tester.tap(find.text('Riya Verma • Dispatch'));
    await tester.pumpAndSettle();

    expect(selectedId, 11);
  });

  testWidgets('Tapping Dashboard KPI box applies corresponding filter and navigates to Tasks',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.initializing = false;
    state.currentUser = const AppUser(
      id: 1,
      name: 'Vinay Admin',
      email: 'admin@vinay.test',
      phone: '+919999999999',
      authProvider: 'local',
      role: 'super_admin',
      department: 'Executive',
      canAddTask: true,
      canAssignTask: true,
      emailVerified: true,
      phoneVerified: true,
      isActive: true,
      mustChangePassword: false,
      createdAt: '2026-12-08',
    );
    state.stats = const DashboardStats(
      total: 12,
      pending: 4,
      inProgress: 3,
      completed: 5,
      overdue: 2,
      dueToday: 1,
      unassigned: 1,
      trashed: 2,
      byCategory: [],
      byAssignee: [],
    );

    bool navigatedToTasks = false;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: DashboardScreen(
              onNavigateTasks: () => navigatedToTasks = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();

    expect(state.filterStatus, 'pending');
    expect(state.showingTrash, false);
    expect(navigatedToTasks, true);
  });

  testWidgets('AppShell adapts navigation and layout cleanly across phone, tablet, and desktop sizes',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.initializing = false;
    state.currentUser = const AppUser(
      id: 1,
      name: 'Vinay Admin',
      email: 'admin@vinay.test',
      phone: '+919999999999',
      authProvider: 'local',
      role: 'super_admin',
      department: 'Executive',
      canAddTask: true,
      canAssignTask: true,
      emailVerified: true,
      phoneVerified: true,
      isActive: true,
      mustChangePassword: false,
      createdAt: '2026-12-08',
    );
    state.stats = const DashboardStats(
      total: 10,
      pending: 4,
      inProgress: 2,
      completed: 4,
      overdue: 1,
      dueToday: 2,
      unassigned: 1,
      trashed: 1,
      byCategory: [],
      byAssignee: [],
    );
    state.allUsers = [state.currentUser!];
    state.tasks = const [
      TaskItem(
        id: 1,
        title: 'Prepare GST Dispatch Challan',
        description: 'Attach signed PDF before 5 PM.',
        priority: 'high',
        categoryId: 1,
        categoryName: 'Dispatch & Logistics',
        dueDate: '2026-12-10',
        dueTime: '17:00',
        dueAt: '2026-12-10 17:00',
        deadlineState: 'upcoming',
        status: 'pending',
        createdBy: 1,
        creatorName: 'Vinay Admin',
        assignedTo: 1,
        assigneeName: 'Vinay Admin',
        assigneeEmail: 'admin@vinay.test',
        assignerName: 'Vinay Admin',
        completerName: null,
        completedAt: null,
        completionNote: null,
        deletedAt: null,
        deleterName: null,
        attachmentCount: 1,
        commentCount: 0,
        createdAt: '2026-12-09',
      ),
    ];

    Future<void> pumpAtSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const AppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1/7 desktop split (240x800): ultra-compact NavigationBar and no overflow across tabs
    await pumpAtSize(const Size(240, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    // 1/4 quadrant (480x540) and Phone portrait (360x800)
    await pumpAtSize(const Size(480, 540));
    expect(find.byType(NavigationBar), findsOneWidget);
    await pumpAtSize(const Size(360, 800));
    expect(find.byType(NavigationBar), findsOneWidget);

    // Short horizontal split (800x300): NavigationRail inside scrollable wrapper
    await pumpAtSize(const Size(800, 300));
    expect(find.byType(NavigationRail), findsOneWidget);

    // 1/2 laptop & Tablet / iPad portrait (768x1024): compact NavigationRail
    await pumpAtSize(const Size(768, 1024));
    expect(find.byType(NavigationBar), findsNothing);
    final compactRail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(compactRail.extended, false);

    // Laptop / MacBook / Web / Desktop (1440x900): extended NavigationRail
    await pumpAtSize(const Size(1440, 900));
    expect(find.byType(NavigationBar), findsNothing);
    final extendedRail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(extendedRail.extended, true);
  });

  test('New unread notifications ring once and are not re-triggered across refreshes', () async {
    SharedPreferences.setMockInitialValues({});
    final triggered = <int>[];
    final state = AppState(
      alertService: NotificationAlertService(
        testCallback: (id, title, body, taskId) async {
          triggered.add(id);
        },
      ),
    );
    state.currentUser = const AppUser(
      id: 7,
      name: 'Staff Member',
      email: 'staff@tve.test',
      phone: '+919876543210',
      authProvider: 'local',
      role: 'user',
      department: 'Sales',
      canAddTask: false,
      canAssignTask: false,
      emailVerified: true,
      phoneVerified: true,
      isActive: true,
      mustChangePassword: false,
      createdAt: '2026-12-09',
    );

    const n1 = AppNotification(
      id: 1,
      taskId: 10,
      title: 'Task Assigned',
      message: 'Follow up with client',
      isRead: false,
      createdAt: '2026-12-09T10:00:00Z',
    );
    const n2 = AppNotification(
      id: 2,
      taskId: 11,
      title: 'Priority Updated',
      message: 'Marked Urgent',
      isRead: false,
      createdAt: '2026-12-09T10:05:00Z',
    );
    const n3 = AppNotification(
      id: 3,
      taskId: 12,
      title: 'New Comment',
      message: 'Please attach invoice PDF',
      isRead: false,
      createdAt: '2026-12-09T10:10:00Z',
    );

    await state.alertForNewNotifications([n2, n1]);
    expect(triggered, [1, 2]);

    // Same unread IDs must not ring again
    await state.alertForNewNotifications([n2, n1]);
    expect(triggered, [1, 2]);

    // Only newly arrived ID 3 rings
    await state.alertForNewNotifications([n3, n2, n1]);
    expect(triggered, [1, 2, 3]);

    state.dispose();
  });
}
