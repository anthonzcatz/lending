<?php

use Carbon\Carbon;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::table('loans', function (Blueprint $table) {
            $table->date('planned_disbursement_date')->nullable()
                ->after('disbursed_at');
            $table->string('repayment_frequency', 24)->default('monthly')
                ->after('planned_disbursement_date');
            $table->unsignedTinyInteger('repayment_day_of_month')->nullable()
                ->after('repayment_frequency');
            $table->date('first_payment_date')->nullable()
                ->after('repayment_day_of_month');
        });

        DB::table('loans')
            ->select('id')
            ->whereNotNull('disbursed_at')
            ->orderBy('id')
            ->chunkById(500, function ($loans): void {
                foreach ($loans as $loan) {
                    $firstDueDate = DB::table('loan_schedules')
                        ->where('loan_id', $loan->id)
                        ->orderBy('installment_no')
                        ->value('due_date');

                    if (! $firstDueDate) {
                        continue;
                    }

                    $firstPaymentDate = Carbon::parse($firstDueDate);
                    DB::table('loans')
                        ->where('id', $loan->id)
                        ->update([
                            'first_payment_date' => $firstPaymentDate->toDateString(),
                            'repayment_day_of_month' => $firstPaymentDate->day,
                        ]);
                }
            });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('loans', function (Blueprint $table) {
            $table->dropColumn([
                'planned_disbursement_date',
                'repayment_frequency',
                'repayment_day_of_month',
                'first_payment_date',
            ]);
        });
    }
};
