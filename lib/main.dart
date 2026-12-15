import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'business_logic/viewmodels/auth_viewmodel.dart';
import 'business_logic/viewmodels/history_viewmodel.dart';
import 'business_logic/viewmodels/profile_viewmodel.dart';
import 'business_logic/viewmodels/search_viewmodel.dart';
import 'business_logic/viewmodels/scan_viewmodel.dart';
import 'data/models/food.dart';
import 'core/theme/app_theme.dart';
import 'presentation/screens/auth/login_page.dart';
import 'presentation/screens/auth/register_page.dart';
import 'presentation/screens/home/home_page.dart';
import 'presentation/screens/home/search_page.dart';
import 'presentation/screens/scan/scan_page.dart';
import 'presentation/screens/history/history_page.dart';
import 'presentation/screens/profile/profile_page.dart';
import 'presentation/screens/product/detail_page.dart';
import 'presentation/screens/compare/compare_select_page.dart';

import 'core/services/ai_service.dart';
import 'core/services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AiService.loadSavedSettings();
  } catch (_) {}
  try {
    await NotificationService.instance.initialize();
  } catch (_) {}
  runApp(const AnLanhApp());
}

class AnLanhApp extends StatelessWidget {
  const AnLanhApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthViewModel()..loadCurrentUser(),
        ),
        ChangeNotifierProvider(
          create: (_) => SearchViewModel()..search(''),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileViewModel()..loadProfile(),
        ),
        ChangeNotifierProvider(
          create: (_) => ScanViewModel(),
        ),
        ChangeNotifierProvider(
          create: (_) => HistoryViewModel()..loadHistory(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Ăn Lành',
        theme: buildAppTheme(),
        routes: {
          '/login': (_) => const LoginPage(),
          '/register': (_) => const RegisterPage(),
          '/search': (_) => const SearchPage(),
        },
        home: const Shell(),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  int? _lastSyncedUserId;
  bool _hasSyncedInitialAuth = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AuthViewModel? authVm;
    try {
      authVm = Provider.of<AuthViewModel?>(context);
    } catch (_) {
      authVm = null;
    }

    if (authVm == null || authVm.isLoading) return;

    final user = authVm.currentUser;
    final uid = user?.id;

    if (!_hasSyncedInitialAuth || uid != _lastSyncedUserId) {
      _hasSyncedInitialAuth = true;
      _lastSyncedUserId = uid;

      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        ProfileViewModel? profileVm;
        HistoryViewModel? historyVm;
        try {
          profileVm = context.read<ProfileViewModel?>();
        } catch (_) {}
        try {
          historyVm = context.read<HistoryViewModel?>();
        } catch (_) {}

        if (user != null && uid != null) {
          if (profileVm != null && profileVm.activeUserId != uid) {
            await profileVm.syncOnLogin(user);
          }
          if (historyVm != null) {
            await historyVm.syncForUser(uid);
          }
        } else {
          if (profileVm != null && profileVm.activeUserId != null) {
            await profileVm.onLogout();
          }
          if (historyVm != null && historyVm.activeUserId != null) {
            await historyVm.syncForUser(null);
          }
        }
      });
    }
  }

  void openFoodDetail(Food food) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailPage(food: food)),
    );
  }

  void openCompareSelect() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CompareSelectPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        onScan: () => setState(() => tab = 1),
        onOpenFood: openFoodDetail,
        onEditProfile: () => setState(() => tab = 3),
        onCompare: openCompareSelect,
        onViewAllHistory: () {
          setState(() => tab = 2);
          try {
            context.read<HistoryViewModel>().loadHistory();
          } catch (_) {}
        },
      ),
      ScanPage(onOpenFood: openFoodDetail),
      HistoryPage(onOpenFood: openFoodDetail),
      const ProfilePage(),
    ];

    return Scaffold(
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) {
          setState(() => tab = value);
          if (value == 2) {
            try {
              context.read<HistoryViewModel>().loadHistory();
            } catch (_) {}
          }
        },
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE4F1E5),
        elevation: 8,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: primaryGreen),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner),
            selectedIcon: Icon(Icons.qr_code_scanner, color: primaryGreen),
            label: 'Quét',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history, color: primaryGreen),
            label: 'Lịch sử',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: primaryGreen),
            label: 'Hồ sơ',
          ),
        ],
      ),
    );
  }
}
