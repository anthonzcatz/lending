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
        Schema::table('payments', function (Blueprint $table) {
            $table->foreignId('bank_account_id')
                ->nullable()
                ->after('method')
                ->constrained('bank_accounts')
                ->nullOnDelete();
            $table->timestamp('reconciled_at')->nullable()->after('bank_account_id');
            $table->foreignId('reconciled_by')
                ->nullable()
                ->after('reconciled_at')
                ->constrained('users')
                ->nullOnDelete();
            $table->index(['organization_id', 'bank_account_id', 'reconciled_at'], 'payments_bank_reconciliation_index');
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('payments', function (Blueprint $table) {
            $table->dropIndex('payments_bank_reconciliation_index');
            $table->dropConstrainedForeignId('reconciled_by');
            $table->dropColumn('reconciled_at');
            $table->dropConstrainedForeignId('bank_account_id');
        });
    }
};
