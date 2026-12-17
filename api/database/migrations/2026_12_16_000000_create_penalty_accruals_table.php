<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('loans', function (Blueprint $table) {
            // Snapshot of the product's penalty rate at loan creation, so
            // later product edits never rewrite existing loans.
            $table->decimal('penalty_rate', 6, 3)->default(0)->after('interest_type');
        });

        // Backfill existing loans from their product.
        DB::table('loans')->update([
            'penalty_rate' => DB::raw(
                'COALESCE((SELECT loan_products.penalty_rate FROM loan_products WHERE loan_products.id = loans.loan_product_id), 0)',
            ),
        ]);

        Schema::create('penalty_accruals', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('loan_id')->constrained()->cascadeOnDelete();
            // Deliberately NOT a foreign key: accruals are an audit ledger
            // and must survive schedule regeneration (restructure). The
            // sentinel 0 marks a loan-level accrual (whole-balance basis);
            // real installment accruals reference the schedule id.
            // (MySQL treats NULLs as distinct in unique indexes, so NULL
            // could not enforce idempotency — 0 can.)
            $table->unsignedBigInteger('loan_schedule_id')->default(0);
            $table->date('accrual_date');
            $table->decimal('basis_amount', 15, 2);
            $table->decimal('rate', 6, 3);
            $table->decimal('amount', 15, 2);
            $table->timestamps();

            // One accrual per loan+schedule per day — the ledger is the
            // idempotency key, so re-running the job is safe.
            $table->unique(['loan_id', 'loan_schedule_id', 'accrual_date'], 'penalty_accrual_day_unique');
            $table->index(['organization_id', 'accrual_date']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('penalty_accruals');
        Schema::table('loans', function (Blueprint $table) {
            $table->dropColumn('penalty_rate');
        });
    }
};
