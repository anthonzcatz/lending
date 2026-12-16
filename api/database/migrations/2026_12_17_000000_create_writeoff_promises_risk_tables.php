<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        // Write-off audit trail + co-maker/collateral on loans.
        Schema::table('loans', function (Blueprint $table) {
            $table->timestamp('written_off_at')->nullable()->after('notes');
            $table->text('write_off_reason')->nullable()->after('written_off_at');
            $table->foreignId('written_off_by')->nullable()
                ->after('write_off_reason')->constrained('users')->nullOnDelete();
            $table->string('comaker_name')->nullable()->after('written_off_by');
            $table->string('comaker_phone', 32)->nullable()->after('comaker_name');
            $table->string('comaker_relation', 64)->nullable()->after('comaker_phone');
            $table->string('collateral_type', 64)->nullable()->after('comaker_relation');
            $table->text('collateral_description')->nullable()->after('collateral_type');
            $table->decimal('collateral_value', 15, 2)->nullable()->after('collateral_description');
        });

        // Borrower risk classification: normal|watch|blacklisted.
        Schema::table('borrowers', function (Blueprint $table) {
            $table->string('risk_level', 24)->default('normal')->after('status')->index();
        });

        // Promise-to-pay records logged by collectors.
        Schema::create('promise_to_pays', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('loan_id')->constrained()->cascadeOnDelete();
            $table->foreignId('borrower_id')->constrained()->cascadeOnDelete();
            $table->date('promised_date')->index();
            $table->decimal('amount', 15, 2)->nullable();
            $table->string('note')->default('');
            $table->string('status', 24)->default('open')->index(); // open|kept|broken
            $table->foreignId('created_by')->nullable()
                ->constrained('users')->nullOnDelete();
            $table->timestamp('resolved_at')->nullable();
            $table->timestamps();
            $table->index(['organization_id', 'status', 'promised_date']);
        });

        // Link journal entries to their source document for reversals.
        Schema::table('journal_entries', function (Blueprint $table) {
            $table->string('source_type')->nullable()->after('recorded_by');
            $table->unsignedBigInteger('source_id')->nullable()->after('source_type');
        });
    }

    public function down(): void
    {
        Schema::table('journal_entries', function (Blueprint $table) {
            $table->dropColumn(['source_type', 'source_id']);
        });
        Schema::dropIfExists('promise_to_pays');
        Schema::table('borrowers', function (Blueprint $table) {
            $table->dropColumn('risk_level');
        });
        Schema::table('loans', function (Blueprint $table) {
            $table->dropConstrainedForeignId('written_off_by');
            $table->dropColumn([
                'written_off_at', 'write_off_reason', 'comaker_name',
                'comaker_phone', 'comaker_relation', 'collateral_type',
                'collateral_description', 'collateral_value',
            ]);
        });
    }
};
