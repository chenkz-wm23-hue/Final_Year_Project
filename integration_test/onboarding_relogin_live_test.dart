import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:final_year_project/app.dart';
import 'package:final_year_project/config/supabase_config.dart';
import 'package:final_year_project/presentation/screens/account_setup_screen.dart';
import 'package:final_year_project/presentation/screens/dashboard_screen.dart';
import 'package:final_year_project/presentation/screens/transaction_form_screen.dart';
import 'package:final_year_project/presentation/state/expense_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final skipSetup in [false, true]) {
    testWidgets(
      'registration with ${skipSetup ? 'skipped' : 'completed'} setup persists through logout and login',
      (tester) async {
        // Exercise the app's real auth screens on Supabase while keeping the
        // existing emulator account's locally stored session isolated.
        final client = SupabaseClient(
          SupabaseConfig.url,
          SupabaseConfig.publishableKey,
          authOptions: const AuthClientOptions(
            authFlowType: AuthFlowType.implicit,
          ),
        );
        addTearDown(client.dispose);
        final stamp = DateTime.now().microsecondsSinceEpoch;
        final email = 'onboarding-relogin-test-$stamp@example.org';
        final random = Random.secure();
        final password =
            'Zq!6${List.generate(24, (_) => random.nextInt(36).toRadixString(36)).join()}';
        const accountName = 'Onboarding Relogin Emulator QA';
        const goalName = 'Laptop';
        const salary = 1432.65;
        final budget = skipSetup ? 850.40 : 1146.12;
        final monthly = skipSetup ? 275.40 : 286.53;
        final target = skipSetup ? 1900.75 : 1200.50;
        final dashboard = find.byType(DashboardScreen);

        Future<void> waitFor(Finder finder) async {
          for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
          expect(finder, findsWidgets);
          await tester.pumpAndSettle();
        }

        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        Future<void> reveal(Finder finder) async {
          await tester.scrollUntilVisible(
            finder,
            215,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
        }

        Future<void> type(int index, String value) async {
          final field = find.byType(TextFormField).at(index);
          await tester.ensureVisible(field);
          await tester.enterText(field, value);
          await tester.pumpAndSettle();
        }

        Future<void> nav(String label) => tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );

        Future<void> signIn() async {
          await type(0, email);
          await type(1, password);
          await tap(find.widgetWithText(FilledButton, 'Login'));
        }

        Future<void> checkVisibleRecords(String phase) async {
          final income = find.text('Income\n${money(salary)}');
          expect(income, findsOneWidget);
          expect(
            find.text('Reserved for goal · ${money(monthly)}'),
            findsOneWidget,
          );
          await reveal(find.text('Monthly budget · ${money(budget)}'));
          await nav('Budget');
          expect(find.text(money(budget)), findsOneWidget);
          await reveal(find.text(goalName));
          expect(find.text('Goal: ${money(target)}'), findsOneWidget);
          expect(
            find.text('Planned savings: ${money(monthly)} per month'),
            findsOneWidget,
          );
          expect(
            find.text('Reserved this month: ${money(monthly)}'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          debugPrint(
            'VISIBLE RECORDS PASS $phase salary=$salary budget=$budget goal=$target monthly=$monthly',
          );
        }

        debugPrint('ONBOARDING RELOGIN QA STAMP $stamp');
        await tester.pumpWidget(SmartExpenseApp(client: client));
        await tap(find.text('Get started'));
        await tap(find.text('Don’t have an account? Register'));
        await type(0, accountName);
        await type(1, email);
        await type(2, password);
        await type(3, password);
        await tap(find.widgetWithText(FilledButton, 'Register'));
        await waitFor(
          find.text(
            'Registration successful. Please log in to set up your account.',
          ),
        );
        expect(client.auth.currentSession, isNull);
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          email,
        );
        debugPrint('REGISTRATION PASS login reopened with registered email');

        await signIn();
        await waitFor(find.byType(AccountSetupScreen));
        final id = client.auth.currentUser!.id;
        debugPrint('ONBOARDING RELOGIN QA ACCOUNT $id');
        if (skipSetup) {
          await tap(find.text('Skip for now'));
          await waitFor(dashboard);
          final empty = ExpenseScope.of(tester.element(dashboard));
          expect(empty.entries, isEmpty);
          expect(empty.budget, 0);
          expect(empty.savingPlan, isNull);
          expect(
            client.auth.currentUser!.userMetadata!['onboarding_skipped'],
            true,
          );
          for (final table in ['transactions', 'budgets', 'saving_goals']) {
            expect(
              await client.from(table).select('user_id').eq('user_id', id),
              isEmpty,
            );
          }
          expect(find.text('Income\nRM 0.00'), findsOneWidget);
          await reveal(find.text('Monthly budget · Not set'));
          debugPrint(
            'SKIP SETUP PASS blank dashboard and no financial rows in Supabase',
          );

          final addIncome = find.text('Add Income');
          await tester.scrollUntilVisible(
            addIncome,
            -215,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(
            tester.element(addIncome),
            alignment: .3,
          );
          await tap(addIncome);
          await type(0, 'Monthly salary added after setup');
          await type(1, salary.toStringAsFixed(2));
          await tap(find.text('Save Income'));
          await waitFor(dashboard);
          expect(find.byType(TransactionFormScreen), findsNothing);

          await nav('Budget');
          await tap(find.text('Set Budget'));
          await type(0, budget.toStringAsFixed(2));
          await tap(find.text('Save'));
          await waitFor(find.text('Update Budget'));
          final setGoal = find.text('Set saving goal');
          await reveal(setGoal);
          await tap(setGoal);
          await type(0, goalName);
          await type(1, target.toStringAsFixed(2));
          await type(2, monthly.toStringAsFixed(2));
          await tap(find.text('Save goal'));
          await waitFor(
            find.text('Planned savings: ${money(monthly)} per month'),
          );
          await nav('Home');
          debugPrint(
            'MANUAL SAVE PASS income, budget and savings goal added after skipping setup',
          );
        } else {
          await type(0, salary.toStringAsFixed(2));
          await tap(find.text('Auto-allocate'));
          await tap(find.text('Use 80/20 plan'));
          await type(2, goalName);
          await type(3, target.toStringAsFixed(2));
          await tap(find.text('Finish setup'));
        }
        await waitFor(dashboard);
        final original = ExpenseScope.of(tester.element(dashboard));
        final salaryId = original.entries.singleWhere((e) => e.income).id;
        await checkVisibleRecords('after setup');
        await nav('Profile');
        await reveal(find.text('Logout'));
        await tap(find.text('Logout'));
        await tap(find.widgetWithText(FilledButton, 'Logout'));
        await waitFor(find.text('Get started'));
        expect(client.auth.currentSession, isNull);
        expect(dashboard, findsNothing);
        debugPrint('LOGOUT PASS signed-in data cleared from navigation');

        await tap(find.text('Get started'));
        await signIn();
        await waitFor(dashboard);
        final reloaded = ExpenseScope.of(tester.element(dashboard));
        expect(identical(original, reloaded), isFalse);
        expect(client.auth.currentUser!.id, id);
        expect(find.byType(AccountSetupScreen), findsNothing);
        if (skipSetup) {
          expect(
            client.auth.currentUser!.userMetadata!['onboarding_skipped'],
            true,
          );
        }
        expect(
          reloaded.entries.where((entry) => entry.income).single.id,
          salaryId,
        );
        await checkVisibleRecords('after login again');

        final dbIncome = await client
            .from('transactions')
            .select('amount')
            .eq('id', salaryId)
            .single();
        final dbBudget = await client
            .from('budgets')
            .select('amount')
            .eq('user_id', id)
            .single();
        final dbGoal = await client
            .from('saving_goals')
            .select('name,target,monthly_amount')
            .eq('user_id', id)
            .single();
        expect(dbIncome['amount'], salary);
        expect(dbBudget['amount'], budget);
        expect(dbGoal, {
          'name': goalName,
          'target': target,
          'monthly_amount': monthly,
        });
        debugPrint(
          'RELOGIN PASS live Supabase records match both screens and salary was not duplicated',
        );
        await tester.pumpWidget(const SizedBox());
        await client.auth.signOut(scope: SignOutScope.local);
      },
    );
  }
}
