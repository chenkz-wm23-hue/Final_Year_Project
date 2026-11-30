import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';
import 'screens/income_screen.dart';
import 'screens/expense_screen.dart';
import 'screens/budget_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/recommendations_screen.dart';
import 'screens/risk_alerts_screen.dart';
import 'screens/add_expense_screen.dart';
import 'screens/receipt_scan_screen.dart';
import 'state/expense_store.dart';
import 'theme/app_colors.dart';
import 'widgets/async_button.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selected = 0;
  bool changingSampleExpenses = false;
  static const labels = [
    'Dashboard',
    'Income',
    'Expense',
    'Budget',
    'Recommendations',
    'Risk Alerts',
    'Profile',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.south_west,
    Icons.north_east,
    Icons.account_balance_wallet_outlined,
    Icons.lightbulb_outline,
    Icons.shield_outlined,
    Icons.person_outline,
  ];
  static const pages = [
    DashboardScreen(),
    IncomeScreen(),
    ExpenseScreen(),
    BudgetScreen(),
    RecommendationsScreen(),
    RiskAlertsScreen(),
    ProfileScreen(),
  ];

  Future<void> changeSampleExpenses(ExpenseStore store) async {
    final generate = !store.hasSampleExpenses;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          generate ? 'Generate sample expenses?' : 'Remove sample expenses?',
        ),
        content: Text(
          generate
              ? 'Add 27 fictional expenses across the last 9 completed months to try AI Predictive Analytics. You can remove them from this button any time.'
              : 'Remove the generated expenses from your history and analytics.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(generate ? 'Generate' : 'Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => changingSampleExpenses = true);
    try {
      await store.setSampleExpenses(enabled: generate);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            generate
                ? 'Sample expenses added. Scroll to AI Predictive Analytics to see the forecast.'
                : 'Sample expenses removed.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    } finally {
      if (mounted) setState(() => changingSampleExpenses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ExpenseScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Tooltip(
          message: labels[selected],
          child: Text(
            labels[selected],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        backgroundColor: appCanvas,
        actions: [
          IconButton(
            tooltip: 'Risk alerts',
            onPressed: () => setState(() => selected = 5),
            icon: const Icon(Icons.notifications_outlined),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Smart Expense\nTracker',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: appPrimary,
                  ),
                ),
              ),
              for (int i = 0; i < labels.length; i++)
                ListTile(
                  selected: selected == i,
                  selectedColor: appPrimary,
                  selectedTileColor: appTint,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(icons[i]),
                  title: Text(labels[i]),
                  onTap: () {
                    setState(() => selected = i);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      ),
      body: SafeArea(child: pages[selected]),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (selected == 0 && store.showSampleExpenseAction) ...[
            FloatingActionButton.extended(
              heroTag: 'sample-expenses',
              onPressed: changingSampleExpenses
                  ? null
                  : () => changeSampleExpenses(store),
              icon: const Icon(Icons.auto_graph_outlined),
              label: Text(
                changingSampleExpenses
                    ? 'Please wait…'
                    : store.hasSampleExpenses
                    ? 'Remove sample data'
                    : 'Generate sample data',
              ),
            ),
            const SizedBox(height: 10),
          ],
          FloatingActionButton(
            tooltip: 'Add expense',
            backgroundColor: appPrimary,
            foregroundColor: Colors.white,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddExpenseScreen()),
            ),
            child: const Icon(Icons.add),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: [0, 2, 3, 6].contains(selected)
            ? [0, 2, -1, 3, 6].indexOf(selected)
            : 0,
        onDestinationSelected: (i) {
          if (i == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReceiptScanScreen()),
            );
          } else {
            setState(() => selected = [0, 2, -1, 3, 6][i]);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Expense',
          ),
          NavigationDestination(
            icon: CircleAvatar(
              radius: 24,
              backgroundColor: appPrimary,
              child: Icon(Icons.photo_camera_outlined, color: Colors.white),
            ),
            label: 'Scan',
            tooltip: 'Scan receipt',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Budget',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
