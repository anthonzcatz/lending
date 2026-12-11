<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->foreignId('organization_id')
                ->after('id')
                ->constrained()
                ->cascadeOnDelete();
            $table->foreignId('branch_id')->nullable()->after('organization_id')
                ->constrained()->nullOnDelete();
            $table->string('role')->default('staff')->after('password');
            $table->json('permissions')->nullable()->after('role');
            $table->index(['organization_id', 'role']);
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropConstrainedForeignId('organization_id');
            $table->dropConstrainedForeignId('branch_id');
            $table->dropColumn(['role', 'permissions']);
        });
    }
};
