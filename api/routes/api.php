<?php

use App\Http\Controllers\Api\AccountingController;
use App\Http\Controllers\Api\AnalyticsController;
use App\Http\Controllers\Api\AuditLogController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\BorrowerController;
use App\Http\Controllers\Api\CollectionController;
use App\Http\Controllers\Api\ExpenseController;
use App\Http\Controllers\Api\InvestorController;
use App\Http\Controllers\Api\LoanController;
use App\Http\Controllers\Api\NotificationController;
use App\Http\Controllers\Api\PaymentController;
use App\Http\Controllers\Api\ProfitDistributionController;
use App\Http\Controllers\Api\ReportController;
use App\Http\Controllers\Api\SettingsController;
use App\Http\Controllers\Api\SyncController;
use App\Http\Controllers\Api\UserManagementController;
use App\Http\Middleware\SetOrganizationTimezone;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API v1 — Lending Management System mobile backend.
|
| Authenticated routes use Sanctum Bearer tokens issued by /auth/login.
| Tenant isolation is enforced by organization global scopes, while every
| privileged action is also guarded server-side by the permission middleware.
|--------------------------------------------------------------------------
*/

Route::prefix('v1')->group(function () {
    Route::post('/auth/login', [AuthController::class, 'login'])
        ->middleware('throttle:10,1');

    Route::middleware(['auth:sanctum', 'throttle:120,1', SetOrganizationTimezone::class, 'account.usable'])->group(function () {
        // Auth/session — allowed without a permission because every user
        // must be able to inspect or end their own session.
        Route::get('/auth/me', [AuthController::class, 'me']);
        Route::post('/auth/logout', [AuthController::class, 'logout']);
        Route::post('/auth/password', [AuthController::class, 'changePassword']);

        // Borrowers
        Route::get('/borrowers', [BorrowerController::class, 'index'])
            ->middleware('permission:borrowers.view');
        Route::post('/borrowers', [BorrowerController::class, 'store'])
            ->middleware('permission:borrowers.create');
        Route::get('/borrowers/{borrower}', [BorrowerController::class, 'show'])
            ->middleware('permission:borrowers.view');
        Route::put('/borrowers/{borrower}', [BorrowerController::class, 'update'])
            ->middleware('permission:borrowers.edit');
        Route::get('/borrowers/{borrower}/documents', [BorrowerController::class, 'documents'])
            ->middleware('permission:borrowers.view');
        Route::post('/borrowers/{borrower}/documents', [BorrowerController::class, 'storeDocument'])
            ->middleware('permission:borrowers.edit');
        Route::get('/borrowers/{borrower}/loans', [BorrowerController::class, 'loans'])
            ->middleware('permission:loans.view');
        Route::get('/borrowers/{borrower}/payments', [BorrowerController::class, 'payments'])
            ->middleware('permission:payments.view');
        Route::get('/documents/{document}/download', [BorrowerController::class, 'downloadDocument'])
            ->middleware('permission:borrowers.view');

        // Loans + products
        Route::get('/loan-products', [LoanController::class, 'products'])
            ->middleware('permission:loans.view');
        Route::post('/loan-products', [LoanController::class, 'storeProduct'])
            ->middleware('permission:settings.manage');
        Route::get('/loan-products/{loan_product}', [LoanController::class, 'productDetail'])
            ->middleware('permission:loans.view');
        Route::put('/loan-products/{loan_product}', [LoanController::class, 'updateProduct'])
            ->middleware('permission:settings.manage');
        Route::get('/loans', [LoanController::class, 'index'])
            ->middleware('permission:loans.view');
        Route::post('/loans', [LoanController::class, 'store'])
            ->middleware('permission:loans.create');
        Route::get('/loans/{loan}', [LoanController::class, 'show'])
            ->middleware('permission:loans.view');
        Route::post('/loans/{loan}/approve', [LoanController::class, 'approve'])
            ->middleware('permission:loans.approve');
        Route::post('/loans/{loan}/reject', [LoanController::class, 'reject'])
            ->middleware('permission:loans.approve');
        Route::get('/loans/{loan}/schedule', [LoanController::class, 'schedule'])
            ->middleware('permission:loans.view');
        Route::post('/loans/{loan}/settle', [LoanController::class, 'settle'])
            ->middleware('permission:loans.settle');
        Route::post('/loans/{loan}/restructure', [LoanController::class, 'restructure'])
            ->middleware('permission:loans.restructure');
        Route::post('/loans/{loan}/write-off', [LoanController::class, 'writeOff'])
            ->middleware('permission:loans.writeoff');
        Route::get('/loans/{loan}/promises', [LoanController::class, 'promises'])
            ->middleware('permission:collections.view');
        Route::post('/loans/{loan}/promises', [LoanController::class, 'storePromise'])
            ->middleware('permission:collections.manage');

        // Collections
        Route::get('/collections/dashboard', [CollectionController::class, 'dashboard'])
            ->middleware('permission:collections.view');
        Route::get('/collections/due', [CollectionController::class, 'due'])
            ->middleware('permission:collections.view');
        Route::get('/collections/overdue', [CollectionController::class, 'overdue'])
            ->middleware('permission:collections.view');
        Route::get('/collections/promises', [CollectionController::class, 'promises'])
            ->middleware('permission:collections.view');

        // Payments
        Route::get('/payments', [PaymentController::class, 'index'])
            ->middleware('permission:payments.view');
        Route::post('/payments', [PaymentController::class, 'store'])
            ->middleware('permission:payments.record');
        Route::post('/payments/preview', [PaymentController::class, 'preview'])
            ->middleware('permission:payments.view');
        Route::get('/payments/{payment}', [PaymentController::class, 'show'])
            ->middleware('permission:payments.view');
        Route::post('/payments/{payment}/reverse', [PaymentController::class, 'reverse'])
            ->middleware('permission:payments.reverse');

        // Investors + profit sharing
        Route::get('/investors', [InvestorController::class, 'index'])
            ->middleware('permission:investors.view');
        Route::post('/investors', [InvestorController::class, 'store'])
            ->middleware('permission:investors.manage');
        Route::get('/investors/{investor}', [InvestorController::class, 'show'])
            ->middleware('permission:investors.view');
        Route::put('/investors/{investor}', [InvestorController::class, 'update'])
            ->middleware('permission:investors.manage');
        Route::get('/investors/{investor}/capital', [InvestorController::class, 'capital'])
            ->middleware('permission:investors.view');
        Route::post('/investors/{investor}/capital', [InvestorController::class, 'transact'])
            ->middleware('permission:investors.manage');
        Route::get('/investors/{investor}/statement', [InvestorController::class, 'statement'])
            ->middleware('permission:investors.view');
        Route::get('/profit-distributions', [ProfitDistributionController::class, 'index'])
            ->middleware('permission:investors.view');
        Route::get('/profit-distributions/preview', [ProfitDistributionController::class, 'preview'])
            ->middleware('permission:investors.view');
        Route::post('/profit-distributions', [ProfitDistributionController::class, 'store'])
            ->middleware('permission:investors.manage');

        // Accounting
        Route::get('/accounting/accounts', [AccountingController::class, 'accounts'])
            ->middleware('permission:accounting.view');
        Route::get('/accounting/journal-entries', [AccountingController::class, 'journalEntries'])
            ->middleware('permission:accounting.view');
        Route::post('/accounting/journal-entries', [AccountingController::class, 'storeJournalEntry'])
            ->middleware('permission:accounting.manage');
        Route::get('/accounting/accounts/{account}/ledger', [AccountingController::class, 'ledger'])
            ->middleware('permission:accounting.view');
        Route::get('/accounting/cash-position', [AccountingController::class, 'cashPosition'])
            ->middleware('permission:accounting.view');
        Route::get('/accounting/bank-accounts', [AccountingController::class, 'bankAccounts'])
            ->middleware('permission:accounting.view');
        Route::post('/accounting/bank-accounts', [AccountingController::class, 'storeBankAccount'])
            ->middleware('permission:accounting.manage');
        Route::put('/accounting/bank-accounts/{bank_account}', [AccountingController::class, 'updateBankAccount'])
            ->middleware('permission:accounting.manage');
        Route::get('/accounting/bank-accounts/{bank_account}/reconciliation', [AccountingController::class, 'reconciliation'])
            ->middleware('permission:accounting.view');
        Route::post('/accounting/bank-accounts/{bank_account}/reconciliation/{payment}', [AccountingController::class, 'reconcilePayment'])
            ->middleware('permission:accounting.manage');

        // Expenses
        Route::get('/expenses', [ExpenseController::class, 'index'])
            ->middleware('permission:expenses.view');
        Route::post('/expenses', [ExpenseController::class, 'store'])
            ->middleware('permission:expenses.manage');
        Route::get('/expenses/{expense}', [ExpenseController::class, 'show'])
            ->middleware('permission:expenses.view');
        Route::post('/expenses/{expense}/void', [ExpenseController::class, 'void'])
            ->middleware('permission:expenses.manage');

        // Analytics + reports
        Route::get('/analytics/dashboard', [AnalyticsController::class, 'dashboard'])
            ->middleware('permission:dashboard.view');
        Route::get('/analytics/charts/{key}', [AnalyticsController::class, 'chart'])
            ->middleware('permission:dashboard.view');
        Route::get('/reports/{type}', [ReportController::class, 'run'])
            ->middleware('permission:reports.view');

        // Settings + org. Basic org/branch reads stay available to every
        // authenticated user because receipts and filters need them;
        // mutations and operational configuration require settings.manage.
        Route::get('/branches', [SettingsController::class, 'branches']);
        Route::post('/branches', [SettingsController::class, 'storeBranch'])
            ->middleware('permission:settings.manage');
        Route::put('/branches/{branch}', [SettingsController::class, 'updateBranch'])
            ->middleware('permission:settings.manage');
        Route::put('/settings/organization', [SettingsController::class, 'updateOrganization'])
            ->middleware('permission:settings.manage');
        Route::post('/settings/organization/logo', [SettingsController::class, 'uploadLogo'])
            ->middleware('permission:settings.manage');
        Route::delete('/settings/organization/logo', [SettingsController::class, 'removeLogo'])
            ->middleware('permission:settings.manage');
        Route::get('/settings/organization/logo', [SettingsController::class, 'logo']);
        Route::get('/settings/organization', [SettingsController::class, 'organization']);
        Route::get('/settings/subscription', [SettingsController::class, 'subscription'])
            ->middleware('permission:settings.manage');
        Route::get('/settings/config/{section}', [SettingsController::class, 'configuration'])
            ->middleware('permission:settings.manage');
        Route::put('/settings/config/{section}', [SettingsController::class, 'saveConfiguration'])
            ->middleware('permission:settings.manage');
        Route::get('/users', [SettingsController::class, 'users'])
            ->middleware('permission:users.manage');
        Route::post('/users', [UserManagementController::class, 'store'])
            ->middleware('permission:users.manage');
        Route::put('/users/{user}', [UserManagementController::class, 'update'])
            ->middleware('permission:users.manage');
        Route::post('/users/{user}/disabled', [UserManagementController::class, 'setDisabled'])
            ->middleware('permission:users.manage');
        Route::post('/users/{user}/reset-password', [UserManagementController::class, 'resetPassword'])
            ->middleware('permission:users.manage');
        Route::get('/roles', [SettingsController::class, 'roles'])
            ->middleware('permission:settings.manage');

        // Audit trail
        Route::get('/audit-logs', [AuditLogController::class, 'index'])
            ->middleware('permission:audit.view');
        Route::get('/audit-logs/modules', [AuditLogController::class, 'modules'])
            ->middleware('permission:audit.view');

        // Near-real-time sync metadata — aggregate-only and scoped to
        // the authenticated user's organization/branch permissions.
        Route::get('/sync/status', [SyncController::class, 'status'])
            ->middleware('permission:dashboard.view');

        // Notifications — inherently scoped to the authenticated user.
        Route::get('/notifications', [NotificationController::class, 'index']);
        Route::post('/notifications/{id}/read', [NotificationController::class, 'markRead']);
    });
});
