<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('loan_products', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->string('name');
            $table->text('description')->nullable();
            $table->decimal('interest_rate', 6, 3)->default(0);
            $table->string('interest_type', 24)->default('flat'); // flat|diminishing
            $table->unsignedSmallInteger('term_months')->default(12);
            $table->decimal('min_amount', 15, 2)->default(0);
            $table->decimal('max_amount', 15, 2)->default(0);
            $table->decimal('penalty_rate', 6, 3)->default(0); // daily % on overdue
            $table->boolean('is_active')->default(true);
            $table->timestamps();
            $table->index(['organization_id', 'is_active']);
        });

        Schema::create('loans', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('branch_id')->nullable()->constrained()->nullOnDelete();
            $table->foreignId('borrower_id')->constrained()->cascadeOnDelete();
            $table->foreignId('loan_product_id')->nullable()
                ->constrained()->nullOnDelete();
            $table->string('loan_no', 32)->index();
            $table->decimal('principal', 15, 2);
            $table->decimal('interest_rate', 6, 3)->default(0);
            $table->string('interest_type', 24)->default('flat');
            $table->decimal('interest_amount', 15, 2)->default(0);
            $table->decimal('total_payable', 15, 2);
            $table->decimal('outstanding_principal', 15, 2)->default(0);
            $table->decimal('outstanding_interest', 15, 2)->default(0);
            $table->decimal('outstanding_penalty', 15, 2)->default(0);
            $table->unsignedSmallInteger('term_months');
            $table->string('status', 24)->default('pending')->index();
            // pending|approved|active|settled|rejected|restructured|defaulted
            $table->date('disbursed_at')->nullable();
            $table->date('maturity_date')->nullable();
            $table->foreignId('approved_by')->nullable()
                ->constrained('users')->nullOnDelete();
            $table->text('notes')->nullable();
            $table->timestamps();
            $table->index(['organization_id', 'status']);
            $table->index(['borrower_id', 'status']);
        });

        Schema::create('loan_schedules', function (Blueprint $table) {
            $table->id();
            $table->foreignId('loan_id')->constrained()->cascadeOnDelete();
            $table->unsignedSmallInteger('installment_no');
            $table->date('due_date')->index();
            $table->decimal('amount_due', 15, 2);
            $table->decimal('principal_due', 15, 2)->default(0);
            $table->decimal('interest_due', 15, 2)->default(0);
            $table->decimal('amount_paid', 15, 2)->default(0);
            $table->string('status', 24)->default('pending'); // pending|partial|paid|overdue
            $table->timestamps();
            $table->unique(['loan_id', 'installment_no']);
            $table->index(['due_date', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('loan_schedules');
        Schema::dropIfExists('loans');
        Schema::dropIfExists('loan_products');
    }
};
