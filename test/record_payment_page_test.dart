import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/features/collections/presentation/record_payment_page.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/payment.dart';

Future<void> useCompactPhoneSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  final loan = Loan(
    id: 7,
    loanNo: 'LN-26-00007',
    borrowerId: 3,
    borrowerName: 'Pedro Aquino',
    outstandingPenalty: 25,
    status: 'active',
  );
  final rows = [
    LoanSchedule(
      id: 11,
      loanId: 7,
      installmentNo: 1,
      dueDate: DateTime(2027, 3, 15),
      amountDue: 100,
    ),
    LoanSchedule(
      id: 12,
      loanId: 7,
      installmentNo: 2,
      dueDate: DateTime(2027, 4, 15),
      amountDue: 200,
      amountPaid: 50,
      status: 'partial',
    ),
    LoanSchedule(
      id: 13,
      loanId: 7,
      installmentNo: 3,
      dueDate: DateTime(2027, 5, 15),
      amountDue: 75,
      amountPaid: 75,
      status: 'paid',
    ),
  ];

  testWidgets(
    'selects multiple unpaid installments and calculates partial payment total',
    (tester) async {
      await useCompactPhoneSurface(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loanDetailProvider(7).overrideWith((ref) async => loan),
            loanScheduleProvider(7).overrideWith((ref) async => rows),
          ],
          child: const MaterialApp(home: RecordPaymentPage(loanId: 7)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Next payment due'), findsOneWidget);
      expect(find.text('Installments'), findsOneWidget);
      expect(find.text('GCash'), findsOneWidget);
      expect(find.textContaining('Automatic oldest-first'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Preview allocation')).dy,
        greaterThan(700),
      );
      expect(find.byType(Checkbox), findsNWidgets(2));
      expect(find.text('Installment 3'), findsNothing);

      TextFormField totalField() {
        return tester.widget<TextFormField>(
          find.descendant(
            of: find.byKey(const ValueKey('payment-total-amount')),
            matching: find.byType(TextFormField),
          ),
        );
      }

      Future<void> tapInstallment(int index) async {
        final checkbox = find.byType(Checkbox).at(index);
        tester.widget<Checkbox>(checkbox).onChanged!(true);
        await tester.pumpAndSettle();
      }

      expect(totalField().controller!.text, isEmpty);
      await tapInstallment(0);
      expect(totalField().controller!.text, '125.00');
      expect(totalField().enabled, isFalse);
      expect(find.textContaining('1 installment selected'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('installment-amount-11')),
        '40.00',
      );
      await tester.pumpAndSettle();
      expect(totalField().controller!.text, '65.00');

      await tapInstallment(1);
      expect(totalField().controller!.text, '215.00');
      expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .where((checkbox) => checkbox.value ?? false),
        hasLength(2),
      );
      expect(find.text('Selected installment total'), findsOneWidget);
      expect(find.text('₱190.00'), findsOneWidget);
      expect(find.text('Outstanding penalties'), findsOneWidget);

      tester
          .widget<TextButton>(
            find.byKey(const ValueKey('clear-installment-selections')),
          )
          .onPressed!();
      await tester.pumpAndSettle();
      expect(totalField().controller!.text, isEmpty);
      expect(totalField().enabled, isTrue);
    },
  );

  testWidgets('restores multiple installments selected from the schedule', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loanDetailProvider(7).overrideWith((ref) async => loan),
          loanScheduleProvider(7).overrideWith((ref) async => rows),
        ],
        child: const MaterialApp(
          home: RecordPaymentPage(
            loanId: 7,
            initialScheduleAllocations: [
              SchedulePaymentAllocation(scheduleId: 11, amount: 40),
              SchedulePaymentAllocation(scheduleId: 12, amount: 150),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final totalField = tester.widget<TextFormField>(
      find.descendant(
        of: find.byKey(const ValueKey('payment-total-amount')),
        matching: find.byType(TextFormField),
      ),
    );
    expect(totalField.controller!.text, '215.00');
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .where((checkbox) => checkbox.value ?? false),
      hasLength(2),
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('installment-amount-11')),
          )
          .controller!
          .text,
      '40.00',
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('installment-amount-12')),
          )
          .controller!
          .text,
      '150.00',
    );
  });

  testWidgets('blocks preview when a selected amount exceeds the balance', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loanDetailProvider(7).overrideWith((ref) async => loan),
          loanScheduleProvider(7).overrideWith((ref) async => rows),
        ],
        child: const MaterialApp(home: RecordPaymentPage(loanId: 7)),
      ),
    );
    await tester.pumpAndSettle();

    tester.widget<Checkbox>(find.byType(Checkbox).first).onChanged!(true);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('installment-amount-11')),
      '150.00',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preview allocation'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Check the selected installment amounts'),
      findsOneWidget,
    );
  });
}
