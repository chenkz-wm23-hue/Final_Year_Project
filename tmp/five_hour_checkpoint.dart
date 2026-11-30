import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:final_year_project/main.dart' as app;
import 'package:final_year_project/business_logic/backend_analytics_service.dart';
import 'package:final_year_project/business_logic/expense_validation.dart';
import 'package:final_year_project/presentation/app_shell.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('read-only live session and analytics checkpoint', (tester) async {
    await app.main();
    final shell = find.byType(AppShell);
    for (var i = 0; i < 120 && shell.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(shell, findsOneWidget);
    final store = ExpenseScope.of(tester.element(find.byType(DashboardScreen)));
    final client = Supabase.instance.client;
    final authenticated = await client.auth.getUser();
    expect(authenticated.user?.id, client.auth.currentUser?.id);
    expect(authenticated.user, isNotNull);
    final currentDay = expenseToday();
    expect(store.month, DateTime(currentDay.year, currentDay.month));
    final service = BackendAnalyticsService(client: client);
    final analytics = await service.getMyAnalytics();
    final prediction = await service.getMyPredictiveAnalytics();
    expect(analytics['current_month_spending'], closeTo(store.expense, .01));
    expect(prediction['expenditure_prediction'], isA<Map>());
    expect(tester.takeException(), isNull);
    debugPrint(
      'CHECKPOINT PASS day=${currentDay.toIso8601String().split('T').first} '
      'budget=${store.budget} spending=${store.expense} '
      'forecast=${prediction['expenditure_prediction']['prediction_status']}',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
