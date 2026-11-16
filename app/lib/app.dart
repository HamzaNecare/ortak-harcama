import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:receipt_parser/receipt_parser.dart' show ParsedReceipt;

import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/balances/balances_screen.dart';
import 'features/expenses/add_expense_screen.dart';
import 'features/expenses/expense_detail_screen.dart';
import 'features/groups/group_detail_screen.dart';
import 'features/groups/groups_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Oturum durumu değişince yönlendirme kuralları yeniden değerlendirilir.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      if (auth.isLoading && !auth.hasValue) {
        return loc == '/splash' ? null : '/splash';
      }
      final loggedIn = auth.value != null;
      final onAuthPage = loc == '/login' || loc == '/register';
      if (!loggedIn) return onAuthPage ? null : '/login';
      if (onAuthPage || loc == '/splash') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/', builder: (_, _) => const GroupsScreen()),
      GoRoute(
        path: '/groups/:id',
        builder: (_, state) => GroupDetailScreen(groupId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'balances',
            builder: (_, state) => BalancesScreen(groupId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'expenses/new',
            builder: (_, state) => AddExpenseScreen(
              groupId: state.pathParameters['id']!,
              receipt: state.extra as ParsedReceipt?,
            ),
          ),
          GoRoute(
            path: 'expenses/:eid',
            builder: (_, state) => ExpenseDetailScreen(
              groupId: state.pathParameters['id']!,
              expenseId: state.pathParameters['eid']!,
            ),
          ),
        ],
      ),
      // Hafta 5+: /receipt/scan, /receipt/review ; Hafta 10: /pay/:id
    ],
  );
});

class OrtakHarcamaApp extends ConsumerWidget {
  const OrtakHarcamaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const seed = Color(0xFF00897B);
    return MaterialApp.router(
      title: 'Ortak Harcama',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
