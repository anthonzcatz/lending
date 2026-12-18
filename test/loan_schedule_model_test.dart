import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/shared/models/loan.dart';

void main() {
  test('loan model parses flexible repayment schedule fields', () {
    final loan = Loan.fromJson({
      'id': 7,
      'loan_no': 'LN-2026-00007',
      'borrower_id': 3,
      'term_months': 12,
      'status': 'pending',
      'planned_disbursement_date': '2026-12-17',
      'repayment_frequency': 'weekly',
      'first_payment_date': '2026-12-19',
    });

    expect(loan.plannedDisbursementDate, DateTime(2026, 12, 17));
    expect(loan.repaymentFrequency, 'weekly');
    expect(loan.firstPaymentDate, DateTime(2026, 12, 19));
    expect(loan.repaymentDayOfMonth, isNull);
  });

  test('loan schedule keeps UTC-midnight calendar dates unchanged', () {
    final schedule = LoanSchedule.fromJson({
      'id': 10,
      'loan_id': 7,
      'installment_no': 1,
      'due_date': '2027-03-17T00:00:00.000000Z',
      'amount_due': 100,
    });

    expect(schedule.dueDate, DateTime(2027, 3, 17));
  });

  test('monthly loan model reads the fixed payment day', () {
    final loan = Loan.fromJson({
      'id': 8,
      'loan_no': 'LN-2026-00008',
      'borrower_id': 3,
      'term_months': 12,
      'status': 'pending',
      'repayment_frequency': 'monthly',
      'repayment_day_of_month': 15,
      'first_payment_date': '2027-01-15',
    });

    expect(loan.repaymentFrequency, 'monthly');
    expect(loan.repaymentDayOfMonth, 15);
    expect(loan.firstPaymentDate, DateTime(2027, 1, 15));
  });
  test('loan schedule parses restructured closure metadata', () {
    final schedule = LoanSchedule.fromJson({
      'id': 11,
      'loan_id': 7,
      'installment_no': 1,
      'due_date': '2026-12-01',
      'amount_due': 0,
      'amount_paid': 0,
      'status': 'restructured',
      'original_amount_due': 1100,
      'restructured_at': '2026-12-17T10:00:00.000000Z',
    });

    expect(schedule.isRestructured, isTrue);
    expect(schedule.originalAmountDue, 1100);
    expect(schedule.balance, 0);
  });

}
