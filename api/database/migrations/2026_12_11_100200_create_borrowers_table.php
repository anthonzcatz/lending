<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('borrowers', function (Blueprint $table) {
            $table->id();
            $table->foreignId('organization_id')->constrained()->cascadeOnDelete();
            $table->foreignId('branch_id')->nullable()->constrained()->nullOnDelete();
            $table->string('reference_no', 32)->index();
            $table->string('first_name');
            $table->string('middle_name')->nullable();
            $table->string('last_name');
            $table->string('phone', 32)->nullable();
            $table->string('email')->nullable();
            $table->string('address')->nullable();
            $table->string('status', 24)->default('active')->index();
            $table->text('notes')->nullable();
            $table->timestamps();
            $table->index(['organization_id', 'status']);
            $table->index(['last_name', 'first_name']);
        });

        Schema::create('borrower_documents', function (Blueprint $table) {
            $table->id();
            $table->foreignId('borrower_id')->constrained()->cascadeOnDelete();
            $table->string('name');
            $table->string('type', 32)->default('document');
            $table->string('path'); // private storage path — never public
            $table->unsignedBigInteger('size_bytes')->nullable();
            $table->timestamps();
            $table->index(['borrower_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('borrower_documents');
        Schema::dropIfExists('borrowers');
    }
};
