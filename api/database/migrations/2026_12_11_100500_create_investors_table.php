<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('investors', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->string('name');
            $table->string('email')->nullable();
            $table->string('phone', 32)->nullable();
            $table->string('status', 24)->default('active')->index();
            $table->decimal('total_capital', 15, 2)->default(0);
            $table->decimal('share_percent', 6, 3)->default(0);
            $table->decimal('profit_earned', 15, 2)->default(0);
            $table->timestamps();
            $table->index(['organization_id', 'status']);
        });

        Schema::create('capital_transactions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('investor_id')->constrained()->cascadeOnDelete();
            $table->string('type', 24); // contribution|withdrawal
            $table->decimal('amount', 15, 2);
            $table->string('status', 24)->default('posted');
            $table->timestamp('transacted_at');
            $table->foreignId('recorded_by')->nullable()
                ->constrained('users')->nullOnDelete();
            $table->text('notes')->nullable();
            $table->timestamps();
            $table->index(['investor_id', 'type']);
        });

        Schema::create('profit_distributions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('investor_id')->constrained()->cascadeOnDelete();
            $table->string('period', 7); // YYYY-MM
            $table->decimal('amount', 15, 2);
            $table->decimal('share_percent', 6, 3)->default(0);
            $table->string('status', 24)->default('pending'); // pending|distributed
            $table->timestamp('distributed_at')->nullable();
            $table->timestamps();
            $table->index(['organization_id', 'period']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('profit_distributions');
        Schema::dropIfExists('capital_transactions');
        Schema::dropIfExists('investors');
    }
};
