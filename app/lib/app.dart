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
import 'features/groups/join_screen.dart';
import 'features/payments/pay_screen.dart';
import 'features/payments/payment_screen.dart';
import 'features/recurring/recurring_screen.dart';
import 'features/summary/summary_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Oturum durumu değişince yönlendirme kuralları yeniden değerlendirilir.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  // Davet bağlantısıyla gelen ama giriş yapmamış kişi: giriş/kayıttan sonra oraya döner.
  String? pendingJoin;

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      if (loc.startsWith('/join/')) pendingJoin = loc;

      if (auth.isLoading && !auth.hasValue) {
        return loc == '/splash' ? null : '/splash';
      }
      final loggedIn = auth.value != null;
      final onAuthPage = loc == '/login' || loc == '/register';
      if (!loggedIn) return onAuthPage ? null : '/login';
      if (onAuthPage || loc == '/splash') return pendingJoin ?? '/';
      pendingJoin = null; // hedefe ulaşıldı (ya da kullanıcı başka yere gitti)
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/', builder: (_, _) => const GroupsScreen()),
      GoRoute(
        path: '/join/:code',
        builder: (_, state) => JoinScreen(code: state.pathParameters['code']!),
      ),
      GoRoute(
        path: '/groups/:id',
        builder: (_, state) => GroupDetailScreen(groupId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'balances',
            builder: (_, state) => BalancesScreen(groupId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'summary',
            builder: (_, state) => SummaryScreen(groupId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'recurring',
            builder: (_, state) => RecurringScreen(groupId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'pay/:to',
            builder: (_, state) => PayScreen(
              groupId: state.pathParameters['id']!,
              toUserId: state.pathParameters['to']!,
            ),
          ),
          GoRoute(
            path: 'payments/:pid',
            builder: (_, state) => PaymentScreen(
              groupId: state.pathParameters['id']!,
              paymentId: state.pathParameters['pid']!,
            ),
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
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) => EditExpenseScreen(
                  groupId: state.pathParameters['id']!,
                  expenseId: state.pathParameters['eid']!,
                ),
              ),
            ],
          ),
        ],
      ),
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
      // Takvim gibi hazır pencereler de Türkçe olsun
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
