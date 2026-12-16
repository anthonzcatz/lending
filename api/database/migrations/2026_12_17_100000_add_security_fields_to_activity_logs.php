<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('activity_logs', function (Blueprint $table) {
            $table->string('ip_address', 45)->nullable()->after('meta');
            $table->string('user_agent', 500)->nullable()->after('ip_address');
            $table->index(['organization_id', 'action']);
            $table->index(['subject_type', 'subject_id']);
        });

        // Pre-auth events (failed logins for unknown emails) have no
        // organization context — the column must accept nulls.
        Schema::table('activity_logs', function (Blueprint $table) {
            $table->foreignId('organization_id')->nullable()->change();
        });
    }

    public function down(): void
    {
        Schema::table('activity_logs', function (Blueprint $table) {
            $table->dropIndex(['organization_id', 'action']);
            $table->dropIndex(['subject_type', 'subject_id']);
            $table->dropColumn(['ip_address', 'user_agent']);
        });

        Schema::table('activity_logs', function (Blueprint $table) {
            $table->foreignId('organization_id')->nullable(false)->change();
        });
    }
};
