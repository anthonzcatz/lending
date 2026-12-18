<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('document_counters', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->string('key', 64);
            $table->unsignedBigInteger('value')->default(0);
            $table->timestamps();
            $table->unique(['organization_id', 'key']);
        });

        // Loans created before branch inheritance was enforced should still
        // belong to their borrower's branch; payments follow their loan.
        foreach (DB::table('loans')->whereNull('branch_id')->cursor() as $loan) {
            $branchId = DB::table('borrowers')
                ->where('id', $loan->borrower_id)
                ->value('branch_id');
            if ($branchId !== null) {
                DB::table('loans')->where('id', $loan->id)->update(['branch_id' => $branchId]);
            }
        }
        foreach (DB::table('payments')->whereNull('branch_id')->cursor() as $payment) {
            $branchId = DB::table('loans')
                ->where('id', $payment->loan_id)
                ->value('branch_id');
            if ($branchId !== null) {
                DB::table('payments')->where('id', $payment->id)->update(['branch_id' => $branchId]);
            }
        }

        Schema::table('payments', function (Blueprint $table) {
            $table->string('idempotency_key', 100)->nullable()->after('receipt_no');
            $table->unique(['organization_id', 'receipt_no'], 'payments_org_receipt_unique');
            $table->unique(['organization_id', 'idempotency_key'], 'payments_org_idempotency_unique');
        });

        Schema::table('loans', function (Blueprint $table) {
            $table->unique(['organization_id', 'loan_no'], 'loans_org_loan_no_unique');
        });

        Schema::table('borrowers', function (Blueprint $table) {
            $table->unique(['organization_id', 'reference_no'], 'borrowers_org_reference_unique');
        });

        Schema::table('journal_entries', function (Blueprint $table) {
            $table->unique(['organization_id', 'entry_no'], 'journal_entries_org_entry_unique');
        });

        Schema::table('profit_distributions', function (Blueprint $table) {
            $table->unique(['organization_id', 'investor_id', 'period'], 'profit_distribution_period_unique');
        });
    }

    public function down(): void
    {
        Schema::table('profit_distributions', function (Blueprint $table) {
            $table->dropUnique('profit_distribution_period_unique');
        });
        Schema::table('journal_entries', function (Blueprint $table) {
            $table->dropUnique('journal_entries_org_entry_unique');
        });
        Schema::table('borrowers', function (Blueprint $table) {
            $table->dropUnique('borrowers_org_reference_unique');
        });
        Schema::table('loans', function (Blueprint $table) {
            $table->dropUnique('loans_org_loan_no_unique');
        });
        Schema::table('payments', function (Blueprint $table) {
            $table->dropUnique('payments_org_idempotency_unique');
            $table->dropUnique('payments_org_receipt_unique');
            $table->dropColumn('idempotency_key');
        });
        Schema::dropIfExists('document_counters');
    }
};
