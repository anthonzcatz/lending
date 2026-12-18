import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/presentation/loan_schedule_page.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/user.dart';

class _CollectorAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    user: AppUser(
      id: 1,
      name: 'Collector',
      email: 'collector@example.com',
      role: 'collector',
      permissions: ['payments.record'],
    ),
  );
}

void main() {
  testWidgets(
    'shows pending, paid, and all tabs and accepts a partial installment amount',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final rows = [
        LoanSchedule(
          id: 1,
          loanId: 7,
          installmentNo: 1,
          dueDate: DateTime(2027, 3, 15),
          amountDue: 100,
          principalDue: 90,
          interestDue: 10,
        ),
        LoanSchedule(
          id: 2,
          loanId: 7,
          installmentNo: 2,
          dueDate: DateTime(2027, 4, 15),
          amountDue: 200,
          principalDue: 180,
          interestDue: 20,
        ),
        LoanSchedule(
          id: 3,
          loanId: 7,
          installmentNo: 3,
          dueDate: DateTime(2027, 5, 15),
          amountDue: 150,
          principalDue: 135,
          interestDue: 15,
          amountPaid: 150,
          status: 'paid',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_CollectorAuthController.new),
            loanScheduleProvider(7).overrideWith((ref) async => rows),
          ],
          child: const MaterialApp(home: LoanSchedulePage(loanId: 7)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Repayment progress'), findsOneWidget);
      expect(find.text('1/3 paid'), findsOneWidget);
      expect(find.text('Pending (2)'), findsOneWidget);
      expect(find.text('Paid (1)'), findsOneWidget);
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Installment 1'), findsOneWidget);
      expect(find.text('Installment 2'), findsOneWidget);
      expect(find.text('Installment 3'), findsNothing);

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Amount to apply'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      await tester.enterText(find.byType(TextField), '75.00');
      await tester.pumpAndSettle();
      final continueButton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('pay-selected-installments')),
      );
      expect(continueButton.onPressed, isNotNull);
      expect(find.text('₱75.00'), findsOneWidget);

      await tester.tap(find.text('Paid (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Installment 3'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);

      await tester.tap(find.text('All (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Installment 1'), findsOneWidget);
      expect(find.text('Installment 2'), findsOneWidget);
      expect(find.text('Installment 3'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(
        find.byKey(const ValueKey('pay-selected-installments')),
        findsNothing,
      );
    },
  );
}
