<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::table('loan_schedules', function (Blueprint $table) {
            $table->decimal('original_amount_due', 15, 2)
                ->nullable()
                ->after('amount_due');
            $table->decimal('original_principal_due', 15, 2)
                ->nullable()
                ->after('principal_due');
            $table->decimal('original_interest_due', 15, 2)
                ->nullable()
                ->after('interest_due');
            $table->timestamp('restructured_at')
                ->nullable()
                ->after('status')
                ->index();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('loan_schedules', function (Blueprint $table) {
            $table->dropIndex(['restructured_at']);
            $table->dropColumn([
                'original_amount_due',
                'original_principal_due',
                'original_interest_due',
                'restructured_at',
            ]);
        });
    }
};
