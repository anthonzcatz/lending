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
use App\Http\Controllers\Api\UserManagementController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API v1 — Lending Management System mobile backend.
|
| All endpoints return JSON. Authenticated routes use Sanctum Bearer
| tokens issued by /auth/login. Every tenant-scoped table enforces
| organization_id isolation via a global scope.
|--------------------------------------------------------------------------
*/

Route::prefix('v1')->group(function () {
    Route::post('/auth/login', [AuthController::class, 'login'])
        ->middleware('throttle:10,1');

    Route::middleware('auth:sanctum')->group(function () {
        // Auth
        Route::get('/auth/me', [AuthController::class, 'me']);
        Route::post('/auth/logout', [AuthController::class, 'logout']);
        Route::post('/auth/password', [AuthController::class, 'changePassword']);

        // Borrowers
        Route::get('/borrowers', [BorrowerController::class, 'index']);
        Route::post('/borrowers', [BorrowerController::class, 'store']);
        Route::get('/borrowers/{borrower}', [BorrowerController::class, 'show']);
        Route::put('/borrowers/{borrower}', [BorrowerController::class, 'update']);
        Route::get('/borrowers/{borrower}/documents', [BorrowerController::class, 'documents']);
        Route::post('/borrowers/{borrower}/documents', [BorrowerController::class, 'storeDocument']);
        Route::get('/borrowers/{borrower}/loans', [BorrowerController::class, 'loans']);
        Route::get('/borrowers/{borrower}/payments', [BorrowerController::class, 'payments']);
        Route::get('/documents/{document}/download', [BorrowerController::class, 'downloadDocument']);

        // Loans + products
        Route::get('/loan-products', [LoanController::class, 'products']);
        Route::get('/loan-products/{loan_product}', [LoanController::class, 'productDetail']);
        Route::get('/loans', [LoanController::class, 'index']);
        Route::post('/loans', [LoanController::class, 'store']);
        Route::get('/loans/{loan}', [LoanController::class, 'show']);
        Route::post('/loans/{loan}/approve', [LoanController::class, 'approve']);
        Route::post('/loans/{loan}/reject', [LoanController::class, 'reject']);
        Route::get('/loans/{loan}/schedule', [LoanController::class, 'schedule']);
        Route::post('/loans/{loan}/settle', [LoanController::class, 'settle']);
        Route::post('/loans/{loan}/restructure', [LoanController::class, 'restructure']);
        Route::post('/loans/{loan}/write-off', [LoanController::class, 'writeOff']);
        Route::get('/loans/{loan}/promises', [LoanController::class, 'promises']);
        Route::post('/loans/{loan}/promises', [LoanController::class, 'storePromise']);

        // Collections
        Route::get('/collections/dashboard', [CollectionController::class, 'dashboard']);
        Route::get('/collections/due', [CollectionController::class, 'due']);
        Route::get('/collections/overdue', [CollectionController::class, 'overdue']);
        Route::get('/collections/promises', [CollectionController::class, 'promises']);

        // Payments
        Route::get('/payments', [PaymentController::class, 'index']);
        Route::post('/payments', [PaymentController::class, 'store']);
        Route::post('/payments/preview', [PaymentController::class, 'preview']);
        Route::get('/payments/{payment}', [PaymentController::class, 'show']);
        Route::post('/payments/{payment}/reverse', [PaymentController::class, 'reverse']);

        // Investors + profit sharing
        Route::get('/investors', [InvestorController::class, 'index']);
        Route::post('/investors', [InvestorController::class, 'store']);
        Route::get('/investors/{investor}', [InvestorController::class, 'show']);
        Route::put('/investors/{investor}', [InvestorController::class, 'update']);
        Route::get('/investors/{investor}/capital', [InvestorController::class, 'capital']);
        Route::post('/investors/{investor}/capital', [InvestorController::class, 'transact']);
        Route::get('/investors/{investor}/statement', [InvestorController::class, 'statement']);
        Route::get('/profit-distributions', [ProfitDistributionController::class, 'index']);
        Route::get('/profit-distributions/preview', [ProfitDistributionController::class, 'preview']);
        Route::post('/profit-distributions', [ProfitDistributionController::class, 'store']);

        // Accounting
        Route::get('/accounting/accounts', [AccountingController::class, 'accounts']);
        Route::get('/accounting/journal-entries', [AccountingController::class, 'journalEntries']);
        Route::post('/accounting/journal-entries', [AccountingController::class, 'storeJournalEntry']);
        Route::get('/accounting/accounts/{account}/ledger', [AccountingController::class, 'ledger']);
        Route::get('/accounting/cash-position', [AccountingController::class, 'cashPosition']);
        Route::get('/accounting/bank-accounts', [AccountingController::class, 'bankAccounts']);
        Route::post('/accounting/bank-accounts', [AccountingController::class, 'storeBankAccount']);
        Route::put('/accounting/bank-accounts/{bank_account}', [AccountingController::class, 'updateBankAccount']);
        Route::get('/accounting/bank-accounts/{bank_account}/reconciliation', [AccountingController::class, 'reconciliation']);

        // Expenses
        Route::get('/expenses', [ExpenseController::class, 'index']);
        Route::post('/expenses', [ExpenseController::class, 'store']);
        Route::get('/expenses/{expense}', [ExpenseController::class, 'show']);
        Route::post('/expenses/{expense}/void', [ExpenseController::class, 'void']);

        // Analytics + reports
        Route::get('/analytics/dashboard', [AnalyticsController::class, 'dashboard']);
        Route::get('/analytics/charts/{key}', [AnalyticsController::class, 'chart']);
        Route::get('/reports/{type}', [ReportController::class, 'run']);

        // Settings + org
        Route::get('/branches', [SettingsController::class, 'branches']);
        Route::post('/branches', [SettingsController::class, 'storeBranch']);
        Route::put('/branches/{branch}', [SettingsController::class, 'updateBranch']);
        Route::put('/settings/organization', [SettingsController::class, 'updateOrganization']);
        Route::post('/settings/organization/logo', [SettingsController::class, 'uploadLogo']);
        Route::delete('/settings/organization/logo', [SettingsController::class, 'removeLogo']);
        Route::get('/settings/organization/logo', [SettingsController::class, 'logo']);
        Route::get('/settings/organization', [SettingsController::class, 'organization']);
        Route::get('/settings/subscription', [SettingsController::class, 'subscription']);
        Route::get('/settings/config/{section}', [SettingsController::class, 'configuration']);
        Route::put('/settings/config/{section}', [SettingsController::class, 'saveConfiguration']);
        Route::get('/users', [SettingsController::class, 'users']);
        Route::post('/users', [UserManagementController::class, 'store']);
        Route::put('/users/{user}', [UserManagementController::class, 'update']);
        Route::post('/users/{user}/disabled', [UserManagementController::class, 'setDisabled']);
        Route::post('/users/{user}/reset-password', [UserManagementController::class, 'resetPassword']);
        Route::get('/roles', [SettingsController::class, 'roles']);

        // Audit trail
        Route::get('/audit-logs', [AuditLogController::class, 'index']);
        Route::get('/audit-logs/modules', [AuditLogController::class, 'modules']);

        // Notifications
        Route::get('/notifications', [NotificationController::class, 'index']);
        Route::post('/notifications/{id}/read', [NotificationController::class, 'markRead']);
    });
});
